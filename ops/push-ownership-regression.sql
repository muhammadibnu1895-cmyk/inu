-- RC6 staged push ownership protection. Verify account switching before deployment.
BEGIN;
CREATE OR REPLACE FUNCTION public.inu_push_register(p_sub jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=auth.uid() AND active AND role IN ('owner','kasir')) THEN RAISE EXCEPTION 'Akses ditolak'; END IF;
 IF coalesce(p_sub->>'endpoint','') !~ '^https://(fcm[.]googleapis[.]com|updates[.]push[.]services[.]mozilla[.]com|web[.]push[.]apple[.]com|[a-z0-9-]+[.]notify[.]windows[.]com)/' OR length(p_sub::text)>4096 OR p_sub->'keys'->>'p256dh' IS NULL OR p_sub->'keys'->>'auth' IS NULL THEN RAISE EXCEPTION 'Subscription tidak valid'; END IF;
 INSERT INTO public.inu_push_subs(endpoint,uid,sub) VALUES(p_sub->>'endpoint',auth.uid(),p_sub)
 ON CONFLICT(endpoint) DO UPDATE SET sub=excluded.sub WHERE inu_push_subs.uid=excluded.uid;
 IF NOT FOUND THEN RAISE EXCEPTION 'Perangkat terdaftar pada akun lain. Nonaktifkan notifikasi akun lama terlebih dahulu'; END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.inu_push_register(jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.inu_push_register(jsonb) TO authenticated;
DO $test$ DECLARE a uuid; b uuid; ep text:='https://fcm.googleapis.com/fcm/send/test-'||gen_random_uuid(); sub jsonb; msg text; BEGIN
SELECT id INTO a FROM public.profiles WHERE active AND role='owner' LIMIT 1;
SELECT id INTO b FROM public.profiles WHERE active AND role='kasir' LIMIT 1;
IF a IS NULL OR b IS NULL THEN RAISE EXCEPTION 'Fixture missing'; END IF;
sub:=jsonb_build_object('endpoint',ep,'keys',jsonb_build_object('p256dh','synthetic','auth','synthetic'));
PERFORM set_config('request.jwt.claim.sub',a::text,true);
PERFORM public.inu_push_register(sub);
PERFORM public.inu_push_register(sub);
PERFORM set_config('request.jwt.claim.sub',b::text,true);
BEGIN
PERFORM public.inu_push_register(sub);
RAISE EXCEPTION 'TEST unexpectedly accepted';
EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS msg=MESSAGE_TEXT; IF msg NOT LIKE 'Perangkat terdaftar pada akun lain%' THEN RAISE; END IF; END;
IF NOT EXISTS(SELECT 1 FROM public.inu_push_subs WHERE endpoint=ep AND uid=a) THEN RAISE EXCEPTION 'Ownership changed'; END IF;
PERFORM set_config('request.jwt.claim.sub',a::text,true);
PERFORM public.inu_push_remove(ep);
PERFORM set_config('request.jwt.claim.sub',b::text,true);
PERFORM public.inu_push_register(sub);
IF NOT EXISTS(SELECT 1 FROM public.inu_push_subs WHERE endpoint=ep AND uid=b) THEN RAISE EXCEPTION 'Transfer failed'; END IF;
END $test$;
SELECT true AS same_account_ok,true AS takeover_rejected,true AS authorized_switch_ok;
ROLLBACK;