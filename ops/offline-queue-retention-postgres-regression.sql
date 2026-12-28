-- Disposable PostgreSQL regression for the RC4 offline queue retention migration.
-- Run only against a throwaway database: psql -v ON_ERROR_STOP=1 -f ops/offline-queue-retention-postgres-regression.sql
\set ON_ERROR_STOP on

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
END $$;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE OR REPLACE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT NULL::uuid $$;
CREATE OR REPLACE FUNCTION public.is_owner() RETURNS boolean LANGUAGE sql STABLE AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.inu_validate_cashier_session() RETURNS void LANGUAGE plpgsql AS $$ BEGIN RETURN; END $$;

CREATE TABLE public.branches(id uuid PRIMARY KEY, name text NOT NULL, active boolean NOT NULL DEFAULT true);
CREATE TABLE public.profiles(
  id uuid PRIMARY KEY,
  branch_id uuid NOT NULL REFERENCES public.branches(id),
  active boolean NOT NULL DEFAULT true,
  role text NOT NULL,
  display_name text NOT NULL
);

INSERT INTO public.branches(id,name) VALUES ('00000000-0000-0000-0000-000000000001','Fixture Branch');
INSERT INTO public.profiles(id,branch_id,role,display_name)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001','kasir','Fixture Cashier');

-- Simulate an older installation whose existing FK still cascades.
CREATE SCHEMA IF NOT EXISTS inu_private;
CREATE TABLE inu_private.offline_queue_devices(
  cashier_id uuid NOT NULL,
  device_id uuid NOT NULL,
  branch_id uuid NOT NULL,
  pending integer NOT NULL,
  blocked integer NOT NULL,
  last_seen timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT offline_queue_devices_cashier_id_fkey
    FOREIGN KEY(cashier_id) REFERENCES public.profiles(id) ON DELETE CASCADE,
  PRIMARY KEY(cashier_id,device_id)
);
INSERT INTO inu_private.offline_queue_devices(cashier_id,device_id,branch_id,pending,blocked)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003',
        '00000000-0000-0000-0000-000000000001',2,1);

\ir ../supabase/offline-queue-monitor.sql

DO $$
DECLARE action "char"; retained integer;
BEGIN
  SELECT c.confdeltype INTO action
  FROM pg_constraint c
  WHERE c.conrelid='inu_private.offline_queue_devices'::regclass
    AND c.conname='offline_queue_devices_cashier_id_fkey';
  IF action IS DISTINCT FROM 'r' THEN
    RAISE EXCEPTION 'upgrade migration did not install ON DELETE RESTRICT (confdeltype=%)', action;
  END IF;

  BEGIN
    DELETE FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000002';
    RAISE EXCEPTION 'profile deletion unexpectedly succeeded';
  EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE 'PASS: profile deletion rejected while queue evidence exists';
  END;

  SELECT count(*) INTO retained FROM inu_private.offline_queue_devices
  WHERE cashier_id='00000000-0000-0000-0000-000000000002' AND pending=2 AND blocked=1;
  IF retained <> 1 THEN RAISE EXCEPTION 'queue evidence was not retained'; END IF;
  RAISE NOTICE 'PASS: existing-installation queue evidence retained';
END $$;

-- Also exercise the fresh-install CREATE TABLE path independently.
DROP TABLE inu_private.offline_queue_devices;
\ir ../supabase/offline-queue-monitor.sql

DO $$
DECLARE action "char";
BEGIN
  SELECT c.confdeltype INTO action
  FROM pg_constraint c
  WHERE c.conrelid='inu_private.offline_queue_devices'::regclass
    AND c.conname='offline_queue_devices_cashier_id_fkey';
  IF action IS DISTINCT FROM 'r' THEN
    RAISE EXCEPTION 'fresh-install table did not install ON DELETE RESTRICT (confdeltype=%)', action;
  END IF;
  RAISE NOTICE 'PASS: fresh-install queue FK uses ON DELETE RESTRICT';
END $$;

-- A fresh-install FK must also retain actual device evidence on attempted deletion.
INSERT INTO inu_private.offline_queue_devices(cashier_id,device_id,branch_id,pending,blocked)
VALUES ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000004',
        '00000000-0000-0000-0000-000000000001',3,2);

DO $$
DECLARE retained integer;
BEGIN
  BEGIN
    DELETE FROM public.profiles WHERE id='00000000-0000-0000-0000-000000000002';
    RAISE EXCEPTION 'fresh-install profile deletion unexpectedly succeeded';
  EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE 'PASS: fresh-install profile deletion rejected while queue evidence exists';
  END;

  SELECT count(*) INTO retained FROM inu_private.offline_queue_devices
  WHERE cashier_id='00000000-0000-0000-0000-000000000002'
    AND device_id='00000000-0000-0000-0000-000000000004'
    AND pending=3 AND blocked=2;
  IF retained <> 1 THEN
    RAISE EXCEPTION 'fresh-install queue evidence was not retained';
  END IF;
  RAISE NOTICE 'PASS: fresh-install queue evidence retained after rejected deletion';
END $$;
