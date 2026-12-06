# Inu Chicken POS — V11.5.7 Backup & Recovery

Status: procedure prepared; backup availability and restore drill not yet verified.

## Backup
- Owner checks production Supabase Dashboard > Database > Backups for available snapshots, retention and PITR entitlement. Record timestamp and status privately.
- If logical exports are needed, use the supported Supabase CLI database dump procedure from a trusted administrator workstation. Include application schemas public and inu_private, roles/schema/data as appropriate; separately account for Auth, Storage objects, Edge Functions, secrets and scheduled jobs. Never commit dumps, credentials, PIN data or customer records to GitHub.
- Encrypt exports, keep access restricted, maintain an independent copy, and verify checksums. Suggested policy: daily backup, 30-day retention subject to plan and owner approval.
- Browser IndexedDB pending payments and queue are not covered by server backups. Preserve devices and reconcile pending transactions before any recovery.

## Restore drill
- Obtain owner approval for a separate isolated recovery environment; never restore over production as a test. Do not use the existing development project.
- Restore a selected backup using supported Supabase procedures; disable outbound notifications and scheduled jobs in the isolated environment before testing. Configure secrets privately.
- Compare snapshot counts, request ID uniqueness, sale item references, financial totals, RLS, RPC grants, price history and review records. Test real authorized login, sale, offline replay and reconciliation using synthetic transactions in isolation.
- Record recovery point, elapsed recovery time, exceptions and approval privately. Do not declare recovery verified without a successful drill.

## Production incident
- Stop affected writes if necessary with owner approval; preserve pending browser data. Record incident and recovery point. Reconcile transactions after the selected recovery point before resuming operations. Production restore requires separate explicit authorization.
- Keep PIN Guard disabled until separately approved; do not change security flags during routine backup checks.

Reference: https://supabase.com/docs/guides/platform/backups
