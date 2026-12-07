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

-- Owner-only daily salary reporting, independent of payment date.
-- Historical unpaid attendance without a frozen rate is explicitly unresolved.
CREATE OR REPLACE FUNCTION public.inu_owner_daily_salary(p_from date DEFAULT NULL,p_to date DEFAULT NULL)
RETURNS TABLE(branch_id uuid, salary_total bigint, unresolved_days bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT public.is_owner() THEN RAISE EXCEPTION 'Hanya Owner aktif'; END IF;
 RETURN QUERY
 WITH days AS (
 SELECT DISTINCT ON (a.cashier_id,a.work_date) a.cashier_id,a.work_date,a.branch_id
 FROM public.cashier_attendance a
 WHERE a.checked_in_at IS NOT NULL AND a.deleted_at IS NULL
 AND (p_from IS NULL OR a.work_date >= p_from)
 AND (p_to IS NULL OR a.work_date < p_to)
 ORDER BY a.cashier_id,a.work_date,a.checked_in_at,a.id
 ), rates AS (
 SELECT d.branch_id,COALESCE(p.daily_rate,f.daily_rate) AS rate
 FROM days d
 LEFT JOIN inu_private.cashier_daily_accrual f ON f.cashier_id=d.cashier_id AND f.work_date=d.work_date
 LEFT JOIN public.cashier_salary_paid_days pd ON pd.cashier_id=d.cashier_id AND pd.work_date=d.work_date
 LEFT JOIN public.cashier_salary_payments p ON p.id=pd.payment_id
 )
 SELECT r.branch_id,COALESCE(sum(r.rate),0)::bigint,count(*) FILTER (WHERE r.rate IS NULL)
 FROM rates r GROUP BY r.branch_id;
END;
$$;
REVOKE ALL ON FUNCTION public.inu_owner_daily_salary(date,date) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.inu_owner_daily_salary(date,date) TO authenticated;
-- Do not activate until payroll uses frozen rates and salary expense classification is reconciled.

-- Reconciliation preflight, verified 2026-12-07: no expense category or
-- description matched salary/advance keywords. This is not proof of classification.
-- Seed only attendance with a recorded rate predating check-in; never overwrite.
INSERT INTO inu_private.cashier_daily_accrual(cashier_id,work_date,branch_id,daily_rate)
SELECT a.cashier_id,a.work_date,a.branch_id,r.daily_rate
FROM public.cashier_attendance a
JOIN public.cashier_daily_rates r ON r.cashier_id=a.cashier_id
WHERE a.deleted_at IS NULL AND a.checked_in_at IS NOT NULL
AND a.work_date=(now() AT TIME ZONE 'Asia/Jakarta')::date
AND r.updated_at <= a.checked_in_at AND r.daily_rate > 0
ON CONFLICT (cashier_id,work_date) DO NOTHING;
-- This remains a staged script; payroll compatibility and explicit expense
-- classification must be verified before enabling the dashboard net calculation.
