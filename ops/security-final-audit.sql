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
