BEGIN;
CREATE OR REPLACE FUNCTION public.inu_owner_daily_salary_detail(p_from date DEFAULT NULL,p_to date DEFAULT NULL)
RETURNS TABLE(branch_id uuid,cashier_name text,work_date date,checked_in_at timestamptz,daily_rate bigint,payment_status text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF public.is_owner() IS NOT TRUE THEN RAISE EXCEPTION 'Hanya Owner aktif'; END IF;
 RETURN QUERY
 WITH days AS (
 SELECT DISTINCT ON (a.cashier_id,a.work_date) a.cashier_id,a.work_date,a.branch_id,a.checked_in_at
 FROM public.cashier_attendance a WHERE a.checked_in_at IS NOT NULL AND a.deleted_at IS NULL
 AND (p_from IS NULL OR a.work_date>=p_from) AND (p_to IS NULL OR a.work_date<p_to)
 ORDER BY a.cashier_id,a.work_date,a.checked_in_at,a.id
 )
 SELECT d.branch_id,pr.display_name::text,d.work_date,d.checked_in_at,COALESCE(p.daily_rate,f.daily_rate),
 CASE WHEN p.id IS NOT NULL THEN 'Sudah dibayar' WHEN f.daily_rate IS NOT NULL THEN 'Belum dibayar' ELSE 'Belum terverifikasi' END
 FROM days d JOIN public.profiles pr ON pr.id=d.cashier_id
 LEFT JOIN inu_private.cashier_daily_accrual f ON f.cashier_id=d.cashier_id AND f.work_date=d.work_date
 LEFT JOIN public.cashier_salary_paid_days pd ON pd.cashier_id=d.cashier_id AND pd.work_date=d.work_date
 LEFT JOIN public.cashier_salary_payments p ON p.id=pd.payment_id
 ORDER BY d.work_date DESC,pr.display_name;
END; $$;
REVOKE ALL ON FUNCTION public.inu_owner_daily_salary_detail(date,date) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.inu_owner_daily_salary_detail(date,date) TO authenticated;
COMMIT;
