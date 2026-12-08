-- ISOLATED DEVELOPMENT ONLY. Never run on production.
-- Negative regression: all sale entry points must reject an invalid session
-- before inspecting the payload or writing a sale. All changes roll back.
BEGIN;
UPDATE inu_private.offline_security_config SET pin_guard_enabled=true WHERE singleton;
DO $test$
DECLARE u uuid; b uuid; m text; q text;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM inu_private.offline_security_config WHERE singleton AND pin_guard_enabled) THEN RAISE EXCEPTION 'Guard fixture missing'; END IF;
 SELECT p.id,p.branch_id INTO u,b FROM public.profiles p JOIN public.branches br ON br.id=p.branch_id WHERE p.active AND p.role='kasir' AND br.active LIMIT 1;
 IF u IS NULL THEN RAISE EXCEPTION 'Missing cashier fixture'; END IF;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 PERFORM set_config('request.jwt.claims',jsonb_build_object('sub',u,'session_id','invalid')::text,true);
 SET LOCAL ROLE authenticated;
 IF current_user<>'authenticated' OR auth.uid() IS DISTINCT FROM u THEN RAISE EXCEPTION 'Invalid fixture'; END IF;
 FOREACH q IN ARRAY ARRAY[
 'SELECT public.create_sale(NULL::jsonb,NULL::text,NULL::uuid,NULL::uuid)',
 'SELECT public.create_sale(NULL::jsonb,NULL::text,NULL::uuid,NULL::uuid,NULL::numeric)',
 'SELECT public.create_sale_offline(NULL::jsonb,NULL::text,NULL::uuid,NULL::uuid,NULL::timestamptz,NULL::numeric)'
 ] LOOP
 BEGIN
 EXECUTE q;
 RAISE EXCEPTION 'Unexpected sale access';
 EXCEPTION WHEN OTHERS THEN
 GET STACKED DIAGNOSTICS m=MESSAGE_TEXT;
 IF m<>'Sesi tidak valid. Silakan login ulang' THEN RAISE; END IF;
 END;
 END LOOP;
END $test$;
SELECT true AS all_three_sale_entrypoints_reject_invalid_session;
ROLLBACK;
