-- RC6: staged hardening; deploy only after cashier session regression passes.
BEGIN;
CREATE OR REPLACE FUNCTION public.inu_cashier_branch_totals()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $$
DECLARE v_branch uuid;
BEGIN
 PERFORM public.inu_validate_cashier_session();
 v_branch := public.my_branch_id();
 IF v_branch IS NULL OR NOT EXISTS (SELECT 1 FROM public.branches b WHERE b.id=v_branch AND b.active) THEN
 RETURN NULL;
 END IF;
 RETURN (SELECT jsonb_build_object('revenue',coalesce(sum(s.total),0),'cash',coalesce(sum(s.total) FILTER(WHERE s.payment_method='tunai'),0),'qris',coalesce(sum(s.total) FILTER(WHERE s.payment_method='non_tunai'),0),'count',count(*))
 FROM public.sales s WHERE s.branch_id=v_branch AND s.status='completed'
 AND s.sold_at>=((now() AT TIME ZONE 'Asia/Jakarta')::date::timestamp AT TIME ZONE 'Asia/Jakarta')
 AND s.sold_at<(((now() AT TIME ZONE 'Asia/Jakarta')::date+1)::timestamp AT TIME ZONE 'Asia/Jakarta'));
END;
$$;
REVOKE ALL ON FUNCTION public.inu_cashier_branch_totals() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.inu_cashier_branch_totals() TO authenticated;
DO $test$ DECLARE u uuid; msg text; BEGIN
SELECT p.id INTO u FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id WHERE p.active AND p.role='kasir' AND b.active LIMIT 1;
IF u IS NULL THEN RAISE EXCEPTION 'Fixture missing'; END IF;
PERFORM set_config('request.jwt.claim.sub',u::text,true);
PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id',gen_random_uuid())::text,true);
BEGIN
PERFORM public.inu_cashier_branch_totals();
RAISE EXCEPTION 'TEST unexpectedly accepted';
EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg <> 'Sesi PIN belum diverifikasi hari ini' THEN RAISE; END IF; END;
PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id','invalid')::text,true);
BEGIN
PERFORM public.inu_cashier_branch_totals();
RAISE EXCEPTION 'TEST unexpectedly accepted';
EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg <> 'Sesi tidak valid. Silakan login ulang' THEN RAISE; END IF; END;
END $test$;
SELECT true AS unverified_pin_rejected,true AS invalid_session_rejected;
ROLLBACK;