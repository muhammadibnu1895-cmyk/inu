# Inu Chicken POS — V11.5.7 Backup & Recovery

Status: RC5 production integrity preflight passed on 2026-12-07. Independent encrypted backup and recovery-test workflow success verified on 2026-12-08. Full application recovery acceptance remains pending.

## RC5 acceptance gates
- [x] Production read-only integrity queries executed: no orphan items, duplicate request IDs, pending reviews, unprotected public tables or completed-sale subtotal mismatches detected.
- [x] Branch financial reconciliation executed; void sales excluded.
- [ ] Confirm automatic backup schedule, retention and last successful snapshot in Supabase Dashboard.
- [ ] Verify independent encrypted backup and checksum.
- [ ] Restore into a separate approved recovery environment and compare same-recovery-point aggregates using `ops/backup-integrity.sql`.
- [ ] Record recovery duration and owner acceptance privately.

Independent backup repository workflow evidence (restricted access): encrypted backup run 47724786768 succeeded on 2026-12-07; recovery test run 47638512498 succeeded on 2026-12-06. These workflow conclusions do not independently establish full Auth/RLS/RPC recovery, checksum details, recovery duration, or owner acceptance. No newer backup run was visible at verification; confirm schedule and freshness privately.

Preflight is not a backup. Do not publish financial totals, branch identifiers or backup artifacts in this repository. A successful application CI run does not verify recovery.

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
