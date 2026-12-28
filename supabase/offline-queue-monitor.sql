BEGIN;
CREATE TABLE IF NOT EXISTS inu_private.offline_queue_devices (
 cashier_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
 device_id uuid NOT NULL,
 branch_id uuid NOT NULL REFERENCES public.branches(id),
 pending integer NOT NULL CHECK (pending >= 0),
 blocked integer NOT NULL CHECK (blocked >= 0 AND blocked <= pending),
 last_seen timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY (cashier_id, device_id)
);
-- Reconcile existing installations too: CREATE TABLE IF NOT EXISTS does not change an old FK.
ALTER TABLE inu_private.offline_queue_devices DROP CONSTRAINT IF EXISTS offline_queue_devices_cashier_id_fkey;
ALTER TABLE inu_private.offline_queue_devices ADD CONSTRAINT offline_queue_devices_cashier_id_fkey FOREIGN KEY (cashier_id) REFERENCES public.profiles(id) ON DELETE RESTRICT;
ALTER TABLE inu_private.offline_queue_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON inu_private.offline_queue_devices FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.inu_queue_report(p_device uuid,p_pending integer,p_blocked integer)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_branch uuid; v_uid uuid := auth.uid();
BEGIN
 SELECT p.branch_id INTO v_branch FROM public.profiles p JOIN public.branches b ON b.id=p.branch_id AND b.active WHERE p.id=v_uid AND p.active AND p.role='kasir';
 IF NOT FOUND THEN RAISE EXCEPTION 'Kasir aktif diperlukan'; END IF;
 PERFORM public.inu_validate_cashier_session();
 IF p_device IS NULL OR p_pending IS NULL OR p_blocked IS NULL OR p_pending NOT BETWEEN 0 AND 100000 OR p_blocked NOT BETWEEN 0 AND p_pending THEN RAISE EXCEPTION 'Laporan antrean tidak valid'; END IF;
 INSERT INTO inu_private.offline_queue_devices(cashier_id,device_id,branch_id,pending,blocked,last_seen)
 VALUES(v_uid,p_device,v_branch,p_pending,p_blocked,clock_timestamp())
 ON CONFLICT(cashier_id,device_id) DO UPDATE SET branch_id=EXCLUDED.branch_id,pending=EXCLUDED.pending,blocked=EXCLUDED.blocked,last_seen=EXCLUDED.last_seen;
END; $$;
CREATE OR REPLACE FUNCTION public.inu_queue_monitor()
RETURNS TABLE(cashier_id uuid,device_id uuid,cashier_name text,branch_name text,pending integer,blocked integer,last_seen timestamptz)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF NOT public.is_owner() THEN RAISE EXCEPTION 'Owner aktif diperlukan'; END IF;
 RETURN QUERY SELECT p.id,d.device_id,p.display_name::text,b.name::text,d.pending,d.blocked,d.last_seen
 FROM public.profiles p LEFT JOIN inu_private.offline_queue_devices d ON d.cashier_id=p.id
 LEFT JOIN public.branches b ON b.id=COALESCE(d.branch_id,p.branch_id)
 WHERE p.role='kasir' AND (p.active OR d.device_id IS NOT NULL)
 ORDER BY b.name,p.display_name,d.last_seen DESC;
END; $$;
REVOKE ALL ON FUNCTION public.inu_queue_report(uuid,integer,integer),public.inu_queue_monitor() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.inu_queue_report(uuid,integer,integer),public.inu_queue_monitor() TO authenticated;
COMMIT;
