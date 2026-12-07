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

-- Separate read-only production integrity checks (no payment mutations).
SELECT count(*) AS duplicate_accrual_keys FROM (
 SELECT cashier_id,work_date FROM inu_private.cashier_daily_accrual
 GROUP BY cashier_id,work_date HAVING count(*)>1
) d;
SELECT count(*) AS duplicate_paid_days FROM (
 SELECT cashier_id,work_date FROM public.cashier_salary_paid_days
 GROUP BY cashier_id,work_date HAVING count(*)>1
) d;
SELECT count(*) AS flagged_expenses FROM public.expenses
WHERE concat_ws(' ',category,description) ~* '(gaji|upah|salary|kasbon|wulan|bambang)';
-- Keyword screening is not a definitive payroll expense classification.
-- Isolated trigger regression: repeat the same check-in update and assert
-- that the frozen daily rate and number of accrual records remain unchanged.
BEGIN;
DO $$
DECLARE c uuid; d date; original_rate bigint; actual_rate bigint; n bigint;
BEGIN
 SELECT cashier_id,work_date,daily_rate INTO c,d,original_rate
 FROM inu_private.cashier_daily_accrual
 WHERE work_date=(now() AT TIME ZONE 'Asia/Jakarta')::date LIMIT 1;
 IF c IS NULL THEN RAISE EXCEPTION 'Current-day fixture missing'; END IF;
 UPDATE public.cashier_attendance SET checked_in_at=checked_in_at
 WHERE cashier_id=c AND work_date=d AND deleted_at IS NULL;
 SELECT count(*),min(daily_rate) INTO n,actual_rate
 FROM inu_private.cashier_daily_accrual WHERE cashier_id=c AND work_date=d;
 IF n<>1 OR actual_rate IS DISTINCT FROM original_rate THEN
 RAISE EXCEPTION 'Repeated check-in changed accrual'; END IF;
END $$;
ROLLBACK;

-- Production read-only verification 2026-12-07: {"duplicate_accrual":0,"duplicate_paid":0,"flagged_expenses":0}
-- Isolated mutation regression remains pending.
