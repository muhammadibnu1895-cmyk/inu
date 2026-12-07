-- RC6 defense in depth; preserve existing RPC ownership and grants.
BEGIN;
ALTER TABLE inu_private.pin_credentials ENABLE ROW LEVEL SECURITY;
ALTER TABLE inu_private.pin_login_attempts ENABLE ROW LEVEL SECURITY;
COMMIT;
