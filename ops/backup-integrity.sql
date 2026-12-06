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
COMMIT;
