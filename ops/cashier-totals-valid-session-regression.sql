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
DO $test$ DECLARE r record; actual jsonb; expected jsonb; n int:=0; BEGIN
FOR r IN SELECT p.id uid,p.branch_id,s.session_id FROM inu_private.cashier_pin_sessions s JOIN public.profiles p ON p.id=s.cashier_id JOIN auth.sessions a ON a.id=s.session_id AND a.user_id=p.id JOIN public.branches b ON b.id=p.branch_id WHERE p.active AND p.role='kasir' AND b.active AND s.work_date=(now() AT TIME ZONE 'Asia/Jakarta')::date AND s.pin_verified_at IS NOT NULL AND (a.not_after IS NULL OR a.not_after>now()) LOOP
PERFORM set_config('request.jwt.claim.sub',r.uid::text,true);
PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',r.uid,'session_id',r.session_id)::text,true);
actual:=public.inu_cashier_branch_totals();
SELECT jsonb_build_object('revenue',coalesce(sum(total),0),'cash',coalesce(sum(total) FILTER(WHERE payment_method='tunai'),0),'qris',coalesce(sum(total) FILTER(WHERE payment_method='non_tunai'),0),'count',count(*)) INTO expected FROM public.sales WHERE branch_id=r.branch_id AND status='completed' AND (sold_at AT TIME ZONE 'Asia/Jakarta')::date=(now() AT TIME ZONE 'Asia/Jakarta')::date;
IF actual IS DISTINCT FROM expected THEN RAISE EXCEPTION 'Branch totals mismatch'; END IF;
n:=n+1;
END LOOP;
IF n=0 THEN RAISE EXCEPTION 'No valid session fixture'; END IF;
PERFORM set_config('inu.test_session_count',n::text,true);
END $test$;
SELECT current_setting('inu.test_session_count')::int AS valid_sessions_matched;
ROLLBACK;