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
COMMIT;
