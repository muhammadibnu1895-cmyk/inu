-- Staged only: deploy after UI and regression tests are ready.
BEGIN;
ALTER TABLE public.expenses ADD COLUMN IF NOT EXISTS expense_kind text;
ALTER TABLE public.expenses ADD CONSTRAINT expenses_kind_valid CHECK (expense_kind IN ('operational','salary_payment','cash_advance'));
-- NULL deliberately means historical record not explicitly classified.
-- New records must be classified by the updated UI; no automatic historical rewrite.
COMMENT ON COLUMN public.expenses.expense_kind IS 'Operational expense, salary settlement, or cash advance; NULL means unclassified legacy record.';
COMMIT;
