-- RC6 staged offline input validation; verify existing queues before deployment.
BEGIN;
CREATE OR REPLACE FUNCTION public.create_sale_offline(p_items jsonb, p_payment_method text, p_request_id uuid, p_branch_id uuid, p_sold_at timestamp with time zone, p_cash_received numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_branch uuid;
  v_sale uuid;
  v_existing record;
  v_item jsonb;
  v_id uuid;
  v_qty integer;
  v_price numeric(14,2);
  v_name text;
  v_total numeric := 0;
  v_lines jsonb := '[]'::jsonb;
  v_signature jsonb;
  v_change numeric(14,2);
BEGIN
  IF EXISTS (SELECT 1 FROM inu_private.offline_security_config WHERE singleton AND pin_guard_enabled) THEN
    PERFORM public.inu_validate_cashier_session();
  END IF;
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Login diperlukan'; END IF;
  IF p_request_id IS NULL THEN RAISE EXCEPTION 'ID transaksi diperlukan'; END IF;
  IF p_sold_at IS NULL OR NOT pg_catalog.isfinite(p_sold_at) OR p_sold_at > now() + interval '5 minutes' THEN
    RAISE EXCEPTION 'Waktu transaksi offline tidak valid';
  END IF;
  SELECT role, branch_id INTO v_role, v_branch
  FROM public.profiles WHERE id = v_uid AND active;
  IF NOT FOUND OR v_role NOT IN ('owner','kasir') THEN
    RAISE EXCEPTION 'Profil tidak aktif';
  END IF;
  IF v_role = 'owner' THEN
    v_branch := p_branch_id;
  ELSIF p_branch_id IS DISTINCT FROM v_branch THEN
    RAISE EXCEPTION 'Cabang tidak sesuai Kasir';
  END IF;
  IF v_branch IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.branches WHERE id = v_branch AND active
  ) THEN RAISE EXCEPTION 'Cabang tidak aktif'; END IF;
  IF p_payment_method IS NULL OR p_payment_method NOT IN ('tunai','non_tunai') THEN
    RAISE EXCEPTION 'Metode pembayaran tidak valid';
  END IF;
  IF jsonb_typeof(p_items) IS DISTINCT FROM 'array'
    OR jsonb_array_length(p_items) NOT BETWEEN 1 AND 100
    OR pg_catalog.pg_column_size(p_items) > 32768 THEN
    RAISE EXCEPTION 'Daftar produk tidak valid';
  END IF;

  FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(p_items) LOOP
    IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
       OR (v_item->>'product_id') IS NULL
       OR (v_item->>'qty') IS NULL
       OR (v_item->>'qty') !~ '^[1-9][0-9]{0,2}$'
       OR (v_item->>'unit_price') IS NULL
       OR (v_item->>'unit_price') !~ '^[0-9]{1,12}(\.[0-9]{1,2})?$' THEN
      RAISE EXCEPTION 'Item, jumlah, atau harga offline tidak valid';
    END IF;
    v_id := (v_item->>'product_id')::uuid;
    v_qty := (v_item->>'qty')::integer;
    v_price := (v_item->>'unit_price')::numeric(14,2);
    IF v_price < 0 THEN RAISE EXCEPTION 'Harga negatif tidak diperbolehkan'; END IF;
    v_total := v_total + v_price * v_qty;
    IF v_total > 999999999999.99 THEN RAISE EXCEPTION 'Total terlalu besar'; END IF;
    v_lines := v_lines || pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('product_id',v_id,'qty',v_qty,'unit_price',v_price)
    );
  END LOOP;

  IF p_payment_method = 'tunai' THEN
    IF p_cash_received IS NULL OR p_cash_received < v_total
       OR p_cash_received > 999999999999.99
       OR p_cash_received <> pg_catalog.round(p_cash_received,2) THEN
      RAISE EXCEPTION 'Uang tunai kurang / tidak valid';
    END IF;
    v_change := p_cash_received - v_total;
  ELSIF p_cash_received IS NOT NULL THEN
    RAISE EXCEPTION 'Uang diterima hanya untuk Tunai';
  END IF;

  v_signature := pg_catalog.jsonb_build_object(
    'items',v_lines,'payment_method',p_payment_method,
    'branch_id',v_branch,'sold_at',p_sold_at,
    'cash_received',p_cash_received
  );
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_request_id::text,0)
  );
  SELECT s.id,s.cashier_id,s.branch_id,
         a.new_data->'offline_request_payload' AS request_payload
    INTO v_existing
  FROM public.sales s
  LEFT JOIN public.audit_logs a ON a.entity='sales'
    AND a.entity_id=s.id::text AND a.action='CREATE_SALE_OFFLINE'
  WHERE s.request_id=p_request_id;
  IF FOUND THEN
    IF v_existing.cashier_id IS DISTINCT FROM v_uid
       OR v_existing.branch_id IS DISTINCT FROM v_branch
       OR v_existing.request_payload IS DISTINCT FROM v_signature THEN
      RAISE EXCEPTION 'ID transaksi telah dipakai dengan data berbeda';
    END IF;
    RETURN v_existing.id;
  END IF;

  IF EXISTS (SELECT 1 FROM inu_private.offline_sale_reviews r WHERE r.request_id=p_request_id) THEN
    RAISE EXCEPTION 'INU_PRICE_REVIEW_REQUIRED';
  END IF;
  IF EXISTS (SELECT 1 FROM inu_private.offline_security_config WHERE singleton AND price_guard_enabled) THEN
    PERFORM p.id FROM public.products p WHERE p.id IN (SELECT (x->>'product_id')::uuid FROM pg_catalog.jsonb_array_elements(v_lines) x) ORDER BY p.id FOR SHARE;
    FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(v_lines) LOOP
      IF inu_private.offline_review_reason((v_item->>'product_id')::uuid,(v_item->>'unit_price')::numeric,p_sold_at) IS NOT NULL THEN
        RAISE EXCEPTION 'INU_PRICE_REVIEW_REQUIRED';
      END IF;
    END LOOP;
  END IF;

  PERFORM p.id FROM public.products p WHERE p.id IN (SELECT (x->>'product_id')::uuid FROM pg_catalog.jsonb_array_elements(v_lines) x) ORDER BY p.id FOR SHARE;
  IF EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(v_lines) x WHERE NOT EXISTS (SELECT 1 FROM public.products p WHERE p.id=(x->>'product_id')::uuid)) THEN
    RAISE EXCEPTION 'Produk tidak ditemukan';
  END IF;

  INSERT INTO public.sales(
    branch_id,cashier_id,sold_at,payment_method,total,request_id,
    cash_received,change_amount
  ) VALUES (
    v_branch,v_uid,p_sold_at,p_payment_method,v_total,p_request_id,
    p_cash_received,v_change
  ) RETURNING id INTO v_sale;

  FOR v_item IN SELECT value FROM pg_catalog.jsonb_array_elements(v_lines) LOOP
    SELECT name INTO v_name FROM public.products
    WHERE id=(v_item->>'product_id')::uuid;
    -- subtotal adalah GENERATED COLUMN; database menghitung otomatis.
    INSERT INTO public.sale_items(sale_id,product_name,qty,unit_price)
    VALUES (v_sale,v_name,(v_item->>'qty')::integer,
      (v_item->>'unit_price')::numeric);
  END LOOP;

  INSERT INTO public.audit_logs(actor_id,action,entity,entity_id,new_data)
  VALUES(v_uid,'CREATE_SALE_OFFLINE','sales',v_sale::text,
    pg_catalog.jsonb_build_object('offline_request_payload',v_signature,
      'total',v_total,'source','offline','synced_at',now()));
  RETURN v_sale;
END;
$function$;
DO $test$ DECLARE o uuid; b uuid; p uuid; msg text; BEGIN
SELECT id INTO o FROM public.profiles WHERE role='owner' AND active LIMIT 1;
SELECT id INTO b FROM public.branches WHERE active LIMIT 1;
SELECT id INTO p FROM public.products LIMIT 1;
IF o IS NULL OR b IS NULL OR p IS NULL THEN RAISE EXCEPTION 'Fixture missing'; END IF;
PERFORM set_config('request.jwt.claim.sub',o::text,true);
BEGIN
PERFORM public.create_sale_offline(jsonb_build_array(jsonb_build_object('product_id',p,'qty',1,'unit_price',1000)),'tunai',gen_random_uuid(),b,now(),1000.001);
RAISE EXCEPTION 'TEST unexpectedly accepted';
EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg NOT LIKE 'Uang tunai kurang / tidak valid%' THEN RAISE; END IF; END;
BEGIN
PERFORM public.create_sale_offline(jsonb_build_array(jsonb_build_object('product_id',p,'qty',1,'unit_price',1000,'padding',(SELECT string_agg(md5(i::text),'') FROM generate_series(1,2000) i))),'tunai',gen_random_uuid(),b,now(),1000);
RAISE EXCEPTION 'TEST unexpectedly accepted';
EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg NOT LIKE 'Daftar produk tidak valid%' THEN RAISE; END IF; END;
END $test$;
SELECT true AS precision_rejected,true AS oversized_payload_rejected;
ROLLBACK;