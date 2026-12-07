-- ISOLATED DEVELOPMENT ONLY. Never run on production.
BEGIN;
DO $test$
DECLARE o uuid; b uuid; p uuid; a uuid:=gen_random_uuid(); r uuid:=gen_random_uuid(); s uuid; t timestamptz:=now()-interval '1 year'; items jsonb; msg text;
BEGIN
 SELECT id INTO o FROM public.profiles WHERE active AND role='owner' LIMIT 1;
 SELECT id INTO b FROM public.branches WHERE active LIMIT 1;
 SELECT id INTO p FROM public.products LIMIT 1;
 IF o IS NULL OR b IS NULL OR p IS NULL THEN RAISE EXCEPTION 'Missing fixture'; END IF;
 PERFORM set_config('request.jwt.claim.sub',o::text,true);
 items:=jsonb_build_array(jsonb_build_object('product_id',p,'qty',1,'unit_price',0));
 IF public.inu_offline_review_submit(items,'non_tunai',a,b,t,NULL) IS DISTINCT FROM 'pending' THEN RAISE EXCEPTION 'Approval fixture failed'; END IF;
 IF public.inu_offline_review_submit(items,'non_tunai',a,b,t,NULL) IS DISTINCT FROM 'pending' THEN RAISE EXCEPTION 'Replay failed'; END IF;
 s:=public.inu_offline_review_decide(a,true,'Isolated QC');
 IF s IS NULL OR public.inu_offline_review_decide(a,true,'Isolated QC replay') IS DISTINCT FROM s THEN RAISE EXCEPTION 'Approval replay failed'; END IF;
 IF (SELECT count(*) FROM public.sales WHERE request_id=a)<>1 OR (SELECT count(*) FROM public.sale_items WHERE sale_id=s)<>1 THEN RAISE EXCEPTION 'Duplicate or missing sale'; END IF;
 IF public.inu_offline_review_submit(items,'non_tunai',r,b,t,NULL) IS DISTINCT FROM 'pending' THEN RAISE EXCEPTION 'Rejection fixture failed'; END IF;
 IF public.inu_offline_review_decide(r,false,'Isolated QC') IS NOT NULL OR public.inu_offline_review_decide(r,false,'Isolated QC replay') IS NOT NULL THEN RAISE EXCEPTION 'Rejection returned sale'; END IF;
 IF EXISTS(SELECT 1 FROM public.sales WHERE request_id=r) THEN RAISE EXCEPTION 'Rejected sale exists'; END IF;
 IF NOT EXISTS(SELECT 1 FROM inu_private.offline_sale_reviews WHERE request_id=r AND status='rejected' AND reviewed_by=o) THEN RAISE EXCEPTION 'Missing rejection audit'; END IF;
 BEGIN
 PERFORM public.inu_offline_review_decide(r,true,'Invalid reversal');
 RAISE EXCEPTION 'Reversal accepted';
 EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg<>'Keputusan sudah final' THEN RAISE; END IF; END;
END $test$;
SELECT true AS approval_rejection_replay_passed;
ROLLBACK;
