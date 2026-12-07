-- Owner verification required before execution.
-- Read-only review: all 83 records observed on 2026-12-07 were in the nine categories below.
SELECT id, branch_id, expense_at, category, description, amount
FROM public.expenses WHERE expense_kind IS NULL ORDER BY category, expense_at, id;
-- Candidate classification only; do not infer salary settlement from a name.
SELECT category, count(*) AS records, sum(amount) AS amount
FROM public.expenses
WHERE expense_kind IS NULL
AND category IN ('Ayam','Beras','Cabai','Gas','Keju','Minyak','Royco','Stryfoam','Tepung')
AND concat_ws(' ',category,description) !~* 'gaji|upah|salary|kasbon|wulan|bambang'
GROUP BY category ORDER BY category;
-- No UPDATE until owner confirms the reviewed records.
