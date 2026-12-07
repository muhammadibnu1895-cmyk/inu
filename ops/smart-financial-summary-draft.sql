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

CREATE OR REPLACE FUNCTION public.owner_pay_cashier_salary(p_cashier_id uuid, p_period_start date, p_period_end date, p_cash_advance_deduction bigint DEFAULT 0)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_rate bigint;
  v_days integer;
  v_gross bigint;
  v_balance bigint;
  v_payment uuid;
  v_dates date[];
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.role = 'owner'
      AND p.active = true
  ) THEN
    RAISE EXCEPTION 'Hanya Owner aktif';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = p_cashier_id
      AND p.role = 'kasir'
  ) THEN
    RAISE EXCEPTION 'Kasir tidak ditemukan';
  END IF;

  IF p_period_start IS NULL OR p_period_end IS NULL
     OR p_period_end < p_period_start THEN
    RAISE EXCEPTION 'Periode tidak valid';
  END IF;

  IF p_cash_advance_deduction IS NULL
     OR p_cash_advance_deduction < 0 THEN
    RAISE EXCEPTION 'Potongan tidak valid';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(p_cashier_id::text)
  );

  SELECT pg_catalog.array_agg(
    DISTINCT a.work_date ORDER BY a.work_date
  )
  INTO v_dates
  FROM public.cashier_attendance a
  WHERE a.cashier_id = p_cashier_id
    AND a.work_date BETWEEN p_period_start AND p_period_end
    AND a.checked_in_at IS NOT NULL
    AND a.deleted_at IS NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.cashier_salary_paid_days d
      WHERE d.cashier_id = a.cashier_id
        AND d.work_date = a.work_date
    );

  v_days := COALESCE(
    pg_catalog.array_length(v_dates, 1), 0
  );

  IF v_days = 0 THEN
    RAISE EXCEPTION 'Tidak ada hari yang belum dibayar';
  END IF;

  SELECT r.daily_rate INTO v_rate
  FROM public.cashier_daily_rates r
  WHERE r.cashier_id = p_cashier_id;

  v_rate := COALESCE(v_rate, 33000);
  -- Preserve legacy payroll fallback only for days without a frozen rate.
  SELECT COALESCE(min(x.rate),v_rate) INTO v_rate
  FROM (
    SELECT DISTINCT COALESCE(f.daily_rate,v_rate) AS rate
    FROM public.cashier_attendance a
    LEFT JOIN inu_private.cashier_daily_accrual f ON f.cashier_id=a.cashier_id AND f.work_date=a.work_date
    WHERE a.cashier_id=p_cashier_id AND a.work_date BETWEEN p_period_start AND p_period_end
      AND a.checked_in_at IS NOT NULL AND a.deleted_at IS NULL
      AND NOT EXISTS (SELECT 1 FROM public.cashier_salary_paid_days pd WHERE pd.cashier_id=a.cashier_id AND pd.work_date=a.work_date)
  ) x
  HAVING count(*) <= 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarif berbeda: pisahkan periode pembayaran gaji'; END IF;

  v_gross := v_rate * v_days;

  SELECT COALESCE(sum(a.amount), 0)::bigint
  INTO v_balance
  FROM public.cashier_cash_advances a
  WHERE a.cashier_id = p_cashier_id
    AND a.deleted_at IS NULL;

  v_balance := v_balance - (
    SELECT COALESCE(sum(s.cash_advance_deduction), 0)::bigint
    FROM public.cashier_salary_payments s
    WHERE s.cashier_id = p_cashier_id
  );

  IF p_cash_advance_deduction > v_balance
     OR p_cash_advance_deduction > v_gross THEN
    RAISE EXCEPTION 'Potongan melebihi saldo kasbon atau gaji';
  END IF;

  INSERT INTO public.cashier_salary_payments (
    cashier_id, period_start, period_end,
    daily_rate, days_worked, gross_salary,
    cash_advance_deduction, net_salary,
    paid_by, paid_at
  )
  VALUES (
    p_cashier_id, p_period_start, p_period_end,
    v_rate, v_days, v_gross,
    p_cash_advance_deduction,
    v_gross - p_cash_advance_deduction,
    auth.uid(), now()
  )
  RETURNING id INTO v_payment;

  INSERT INTO public.cashier_salary_paid_days (
    payment_id, cashier_id, work_date
  )
  SELECT
    v_payment,
    p_cashier_id,
    pg_catalog.unnest(v_dates);

  INSERT INTO public.audit_logs (
    actor_id, action, entity, entity_id, new_data
  )
  VALUES (
    auth.uid(),
    'PAY_CASHIER_SALARY',
    'cashier_salary_payments',
    v_payment::text,
    pg_catalog.jsonb_build_object(
      'cashier_id', p_cashier_id,
      'days', v_days,
      'rate', v_rate,
      'gross', v_gross,
      'deduction', p_cash_advance_deduction
    )
  );

  RETURN v_payment;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.owner_salary_preview(p_cashier_id uuid, p_period_start date, p_period_end date, p_deduction bigint DEFAULT 0)
 RETURNS TABLE(hari_belum_dibayar integer, gaji_kotor bigint, saldo_kasbon bigint, potongan_kasbon bigint, gaji_bersih bigint, sisa_kasbon bigint)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_days integer;
  v_gross bigint;
  v_balance bigint;
  v_rate bigint;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.role = 'owner'
      AND p.active = true
  ) THEN
    RAISE EXCEPTION 'Hanya Owner aktif';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = p_cashier_id AND p.role = 'kasir'
  ) THEN
    RAISE EXCEPTION 'Kasir tidak ditemukan';
  END IF;

  IF p_period_start IS NULL OR p_period_end IS NULL
     OR p_period_end < p_period_start THEN
    RAISE EXCEPTION 'Periode tidak valid';
  END IF;

  IF p_deduction IS NULL OR p_deduction < 0 THEN
    RAISE EXCEPTION 'Potongan tidak valid';
  END IF;

  SELECT count(DISTINCT a.work_date)::integer
  INTO v_days
  FROM public.cashier_attendance a
  WHERE a.cashier_id = p_cashier_id
    AND a.work_date BETWEEN p_period_start AND p_period_end
    AND a.checked_in_at IS NOT NULL
    AND a.deleted_at IS NULL
    AND NOT EXISTS (
      SELECT 1 FROM public.cashier_salary_paid_days d
      WHERE d.cashier_id = a.cashier_id
        AND d.work_date = a.work_date
    );

  SELECT r.daily_rate INTO v_rate
  FROM public.cashier_daily_rates r
  WHERE r.cashier_id = p_cashier_id;

  v_rate := COALESCE(v_rate, 33000);
  -- Preserve legacy payroll fallback only for days without a frozen rate.
  SELECT COALESCE(min(x.rate),v_rate) INTO v_rate
  FROM (
    SELECT DISTINCT COALESCE(f.daily_rate,v_rate) AS rate
    FROM public.cashier_attendance a
    LEFT JOIN inu_private.cashier_daily_accrual f ON f.cashier_id=a.cashier_id AND f.work_date=a.work_date
    WHERE a.cashier_id=p_cashier_id AND a.work_date BETWEEN p_period_start AND p_period_end
      AND a.checked_in_at IS NOT NULL AND a.deleted_at IS NULL
      AND NOT EXISTS (SELECT 1 FROM public.cashier_salary_paid_days pd WHERE pd.cashier_id=a.cashier_id AND pd.work_date=a.work_date)
  ) x
  HAVING count(*) <= 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Tarif berbeda: pisahkan periode pembayaran gaji'; END IF;

  v_gross := v_days::bigint * v_rate;

  SELECT COALESCE(sum(a.amount), 0)::bigint
  INTO v_balance
  FROM public.cashier_cash_advances a
  WHERE a.cashier_id = p_cashier_id
    AND a.deleted_at IS NULL;

  v_balance := v_balance - (
    SELECT COALESCE(sum(s.cash_advance_deduction), 0)::bigint
    FROM public.cashier_salary_payments s
    WHERE s.cashier_id = p_cashier_id
  );

  IF p_deduction > v_balance OR p_deduction > v_gross THEN
    RAISE EXCEPTION 'Potongan melebihi saldo kasbon atau gaji';
  END IF;

  RETURN QUERY SELECT
    v_days,
    v_gross,
    v_balance,
    p_deduction,
    v_gross - p_deduction,
    v_balance - p_deduction;
END;
$function$
;

-- Activation step: install only together with frozen-rate payroll functions.
DROP TRIGGER IF EXISTS inu_capture_daily_accrual ON public.cashier_attendance;
CREATE TRIGGER inu_capture_daily_accrual AFTER INSERT OR UPDATE OF checked_in_at ON public.cashier_attendance FOR EACH ROW EXECUTE FUNCTION inu_private.capture_daily_accrual();

-- Production deployment 2026-12-07: verified one enabled attendance trigger
-- and both payroll RPC definitions reference frozen daily accrual. Runtime payroll
-- regression and explicit expense classification remain outstanding.
