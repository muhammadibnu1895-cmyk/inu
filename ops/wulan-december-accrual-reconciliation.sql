BEGIN;
INSERT INTO inu_private.cashier_daily_accrual(cashier_id,work_date,branch_id,daily_rate)
SELECT DISTINCT a.cashier_id,a.work_date,a.branch_id,r.daily_rate
FROM public.cashier_attendance a JOIN public.profiles p ON p.id=a.cashier_id JOIN public.branches b ON b.id=a.branch_id JOIN public.cashier_daily_rates r ON r.cashier_id=a.cashier_id
WHERE p.display_name='Wulan' AND b.name='Inu Chicken - HO' AND a.work_date IN ('2026-12-01','2026-12-03','2026-12-04','2026-12-05') AND a.deleted_at IS NULL AND a.checked_in_at IS NOT NULL AND r.daily_rate=33000 AND r.updated_at<=a.checked_in_at AND NOT EXISTS(SELECT 1 FROM public.cashier_salary_paid_days d WHERE d.cashier_id=a.cashier_id AND d.work_date=a.work_date)
ON CONFLICT(cashier_id,work_date) DO NOTHING;
COMMIT;
