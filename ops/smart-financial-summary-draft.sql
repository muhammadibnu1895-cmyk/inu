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

-- Stage 2: capture only new check-ins from activation onward.
-- Do not attach this trigger before isolated regression and payroll consistency tests.
CREATE OR REPLACE FUNCTION inu_private.capture_daily_accrual()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_rate bigint;
BEGIN
 IF NEW.checked_in_at IS NULL OR NEW.deleted_at IS NOT NULL
 OR NEW.work_date <> (now() AT TIME ZONE 'Asia/Jakarta')::date THEN
   RETURN NEW;
 END IF;
 IF TG_OP = 'UPDATE' THEN
   IF OLD.checked_in_at IS NOT NULL THEN RETURN NEW; END IF;
 END IF;
 SELECT daily_rate INTO v_rate FROM public.cashier_daily_rates
 WHERE cashier_id = NEW.cashier_id;
 -- Match existing payroll default.
 INSERT INTO inu_private.cashier_daily_accrual
 (cashier_id, work_date, branch_id, daily_rate)
 VALUES (NEW.cashier_id, NEW.work_date, NEW.branch_id, COALESCE(v_rate,33000))
 ON CONFLICT (cashier_id, work_date) DO NOTHING;
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION inu_private.capture_daily_accrual() FROM PUBLIC, anon, authenticated;
-- Activation intentionally disabled:
-- CREATE TRIGGER inu_capture_daily_accrual AFTER INSERT OR UPDATE OF checked_in_at
-- ON public.cashier_attendance FOR EACH ROW EXECUTE FUNCTION inu_private.capture_daily_accrual();
-- Preflight production 2026-12-07: zero duplicate valid attendance days.
-- Acceptance: repeated check-in preserves original rate; payment does not remove
-- accrual; cancelled attendance excluded by summary; missing history flagged.
-- Existing payroll preview/payment must use the same frozen rates before activation.
