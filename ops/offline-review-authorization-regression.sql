BEGIN;
DO $test$
DECLARE u uuid; msg text;
BEGIN
 SELECT id INTO u FROM public.profiles WHERE active AND role='kasir' LIMIT 1;
 IF u IS NULL THEN RAISE EXCEPTION 'No cashier fixture'; END IF;
 PERFORM set_config('request.jwt.claim.sub',u::text,true);
 BEGIN
  PERFORM public.inu_offline_review_decide(gen_random_uuid(),true,'QC');
  RAISE EXCEPTION 'Unexpected approval access';
 EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg<>'Akses khusus Owner' THEN RAISE; END IF; END;
 BEGIN
  PERFORM public.inu_offline_review_list();
  RAISE EXCEPTION 'Unexpected list access';
 EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg<>'Akses khusus Owner' THEN RAISE; END IF; END;
END $test$;
SELECT true AS cashier_approval_denied,true AS cashier_list_denied;
ROLLBACK;
