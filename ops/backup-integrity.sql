-- Read-only production preflight; output aggregates only. Not a backup.
BEGIN TRANSACTION READ ONLY;
SELECT now() AS checked_at,
 (SELECT count(*) FROM public.sales) AS sales,
 (SELECT count(*) FROM public.sale_items) AS sale_items,
 (SELECT count(*) FROM public.expenses) AS expenses,
 (SELECT count(*) FROM public.sale_items i LEFT JOIN public.sales s ON s.id=i.sale_id WHERE s.id IS NULL) AS orphan_items,
 (SELECT count(*) FROM (SELECT request_id FROM public.sales WHERE request_id IS NOT NULL GROUP BY request_id HAVING count(*)>1) d) AS duplicate_requests,
 (SELECT count(*) FROM inu_private.offline_sale_reviews WHERE status='pending') AS pending_reviews,
 (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='public' AND c.relkind IN ('r','p') AND NOT c.relrowsecurity) AS tables_without_rls,
 price_guard_enabled, pin_guard_enabled
FROM inu_private.offline_security_config WHERE singleton;
-- Compare these aggregates against the SAME recovery point, not a moving production database.
SELECT b.id AS branch_id, count(s.id) FILTER (WHERE s.status='completed') AS completed_sales,
 count(s.id) FILTER (WHERE s.status='void') AS void_sales,
 coalesce(sum(s.total) FILTER (WHERE s.status='completed' AND s.payment_method='tunai'),0) AS cash,
 coalesce(sum(s.total) FILTER (WHERE s.status='completed' AND s.payment_method='non_tunai'),0) AS non_cash,
 coalesce(sum(s.total) FILTER (WHERE s.status='completed'),0) AS revenue
FROM public.branches b LEFT JOIN public.sales s ON s.branch_id=b.id GROUP BY b.id ORDER BY b.id;
SELECT count(*) AS mismatched_completed_sales FROM public.sales s
LEFT JOIN LATERAL (SELECT sum(subtotal) AS total FROM public.sale_items WHERE sale_id=s.id) i ON true
WHERE s.status='completed' AND s.total IS DISTINCT FROM i.total;
-- Keep output private. A clean preflight does not establish backup or restore success.
COMMIT;
