-- Read-only authorization regression with rollback; use active cashier identity.
BEGIN;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM public.profiles WHERE role='kasir' AND active LIMIT 1),true);
SET LOCAL ROLE authenticated;
DO $$ DECLARE f text; msg text; BEGIN
IF auth.uid() IS NULL OR public.is_owner() THEN RAISE EXCEPTION 'Invalid test identity'; END IF;
FOREACH f IN ARRAY ARRAY['select public.owner_void_sale(null::uuid,null::text)','select public.owner_pay_cashier_salary(null::uuid,null::date,null::date,0::bigint)','select public.owner_update_cashier_pin(null::uuid,null::text)','select public.inu_owner_add_fry_batch(null::uuid,1,''Pagi'',null::text)','select public.inu_queue_monitor()'] LOOP
BEGIN EXECUTE f; RAISE EXCEPTION 'TEST_UNEXPECTED_SUCCESS'; EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg NOT ILIKE '%owner aktif%' THEN RAISE EXCEPTION 'Unexpected result for %: %',f,msg; END IF; END;
END LOOP;
END $$;
SELECT '5 owner RPC authorization checks passed' AS result;
ROLLBACK;
