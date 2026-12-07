-- RC6.1 regression: run in an isolated database with representative attendance.
-- All payment mutations are rolled back. Do not run against live payroll.
BEGIN;
DO $$
DECLARE c uuid; d date; o uuid; before_total bigint; after_total bigint; preview record;
BEGIN
 SELECT id INTO o FROM public.profiles WHERE role='owner' AND active ORDER BY id LIMIT 1;
 SELECT f.cashier_id,f.work_date INTO c,d FROM inu_private.cashier_daily_accrual f
 WHERE EXISTS(SELECT 1 FROM public.cashier_attendance a WHERE a.cashier_id=f.cashier_id AND a.work_date=f.work_date AND a.deleted_at IS NULL AND a.checked_in_at IS NOT NULL)
 AND NOT EXISTS(SELECT 1 FROM public.cashier_salary_paid_days p WHERE p.cashier_id=f.cashier_id AND p.work_date=f.work_date) LIMIT 1;
 IF o IS NULL OR c IS NULL THEN RAISE EXCEPTION 'Regression fixture missing'; END IF;
 PERFORM set_config('request.jwt.claim.sub',o::text,true);
 SELECT sum(salary_total) INTO before_total FROM public.inu_owner_daily_salary(d,d+1);
 SELECT * INTO preview FROM public.owner_salary_preview(c,d,d,0);
 IF preview.hari_belum_dibayar<>1 THEN RAISE EXCEPTION 'Unexpected preview'; END IF;
 PERFORM public.owner_pay_cashier_salary(c,d,d,0);
 SELECT sum(salary_total) INTO after_total FROM public.inu_owner_daily_salary(d,d+1);
 IF before_total IS DISTINCT FROM after_total THEN RAISE EXCEPTION 'Salary accrual changed after payment'; END IF;
 SELECT * INTO preview FROM public.owner_salary_preview(c,d,d,0);
 IF preview.hari_belum_dibayar<>0 THEN RAISE EXCEPTION 'Paid day still payable'; END IF;
END $$;
ROLLBACK;
