-- RC6.1 staged design: review in development before production migration.
-- Existing paid days provide historical rates; unpaid historical days need owner reconciliation.
-- Do not use owner_salary_preview for expense accrual: it excludes paid days.
-- Proposed private ledger: one immutable rate per cashier and work date.
CREATE TABLE IF NOT EXISTS inu_private.cashier_daily_accrual (
 cashier_id uuid NOT NULL REFERENCES public.profiles(id),
 work_date date NOT NULL,
 branch_id uuid NOT NULL REFERENCES public.branches(id),
 daily_rate bigint NOT NULL CHECK (daily_rate > 0),
 recorded_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (cashier_id, work_date)
);
ALTER TABLE inu_private.cashier_daily_accrual ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON inu_private.cashier_daily_accrual FROM PUBLIC, anon, authenticated;
-- Review attendance trigger, payment rate consistency, cancellation/reinstatement,
-- and explicit expense classification before activation. No automatic historical backfill.
-- Owner summary must fail closed for missing rates or unresolved duplicate expenses.
