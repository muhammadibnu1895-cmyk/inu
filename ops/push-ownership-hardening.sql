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
COMMIT;
