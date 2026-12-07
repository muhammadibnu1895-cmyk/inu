BEGIN;
DO $test$
DECLARE u uuid; b uuid; msg text;
BEGIN
 SELECT p.id,x.id INTO u,b FROM public.profiles p JOIN public.branches x ON x.active AND x.id<>p.branch_id WHERE p.active AND p.role='kasir' LIMIT 1;
 IF u IS NULL THEN RAISE EXCEPTION 'Cross-branch fixture missing'; END IF;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 BEGIN
 PERFORM public.inu_offline_review_submit('[]'::jsonb,'non_tunai',gen_random_uuid(),b,now(),NULL);
 RAISE EXCEPTION 'Unexpected cross-branch access';
 EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg<>'Kasir atau cabang tidak valid' THEN RAISE; END IF; END;
END $test$;
SELECT true AS cross_branch_denied;
ROLLBACK;