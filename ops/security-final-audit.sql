-- RC6 read-only access audit. Grants are not equivalent to effective RLS access.
SELECT c.relname, c.relrowsecurity,
 has_table_privilege('anon',c.oid,'SELECT') AS anon_select,
 has_table_privilege('anon',c.oid,'INSERT,UPDATE,DELETE') AS anon_write,
 has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE') AS authenticated_write
FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace
WHERE n.nspname='public' AND c.relkind='r' AND c.relname IN ('sales','sale_items','profiles','expenses','products');
SELECT tablename,policyname,roles,cmd,qual,with_check FROM pg_policies
WHERE schemaname='public' AND tablename IN ('sales','sale_items','profiles','expenses','products');
SELECT proname,pg_get_function_identity_arguments(oid) AS args,
 has_function_privilege('anon',oid,'EXECUTE') AS anon_execute,
 has_function_privilege('authenticated',oid,'EXECUTE') AS authenticated_execute,prosecdef
FROM pg_proc WHERE pronamespace='public'::regnamespace
AND (proname LIKE '%sale%' OR proname LIKE 'inu_queue%' OR proname='inu_cashier_branch_totals');
-- Acceptance requires role-based tests in isolation, session checks and secret rotation.
-- Do not change production permissions or enable PIN guard based solely on this report.

-- Effective anonymous RLS test, executed successfully on production 2026-12-07.
BEGIN TRANSACTION READ ONLY;
SET LOCAL ROLE anon;
SELECT (SELECT count(*) FROM public.sales) AS sales_visible,
 (SELECT count(*) FROM public.sale_items) AS items_visible,
 (SELECT count(*) FROM public.profiles) AS profiles_visible,
 (SELECT count(*) FROM public.expenses) AS expenses_visible,
 (SELECT count(*) FROM public.products) AS products_visible;
ROLLBACK;
-- Expected: all zero (or permission denied if grants are subsequently tightened).
-- Source review: owner_void_sale requires active owner and records an audit entry.
-- Queue reporting validates active cashier, branch, session and bounded counts.
-- Cashier session validator checks daily PIN and auth.sessions; this does not
-- establish that every sale RPC invokes it. Verify call paths and negative tests.
