# Security Patch 02B Part 2 — staged design (not active)
 
## Policy
Automatic acceptance requires current active server price and matching recorded historical price. Client sold_at is not trusted proof of sale time. Pre-history, changed prices and inactive products require review. Do not silently reprice. Proposed maximum automatic age: 24 hours, subject to owner approval. Preserve existing idempotent replay before new price policy checks, after authentication and payload match.

## Reconciliation implementation requirements
1. Private review table keyed by request UUID, with immutable normalized payload, cashier, branch, reason, status, reviewer and timestamps. RLS enabled; no direct client grants.
2. Authenticated cashier submission RPC validates active profile, branch, verified PIN session and bounded payload. Server derives reason and total; no client-supplied approval. Duplicate request must match payload. Review submission is not a sale.
3. Owner-only list and decision RPCs. Explicit reason and audit log for approval or rejection. Approval writes sale/items atomically with request lock, preserving original agreed price; rejection never silently deletes local data. Recheck branch and product identity.
4. Cashier keeps IndexedDB record until confirmed matching committed sale. Review status polling and retry must work for existing blocked records. Distinguish review-required error code from network errors; current regex matches the word offline, so do not rely on message containing that word.
5. Owner UI shows pending reviews, original/current price, quantities, reason, branch, cashier, date and decision. Render untrusted strings as text. No secrets or customer data in reports.
6. Deploy review backend and UI first, verify real RPC and devices, then activate strict price validation. Do not clear storage. Unknown devices are not evidence of empty queues.

## Acceptance tests
- Current valid price accepted; altered, negative, future timestamp, old price and pre-history held or rejected as appropriate.
- Cross-branch submission and cashier approval denied; anon denied; expired PIN session denied.
- Same request replay returns same sale; changed payload rejected; concurrent approval cannot duplicate sale.
- Network failure after commit preserves retry safety; held record survives reload and account switch.
- Owner rejection retains record and audit; approved sale clears local queue only after server confirmation.
- Mobile/dark mode and XSS checks; existing sales, stock, cash and reports unchanged.
 
## Rollout blockers
As observed on 2026-12-08, Bambang has a registered device with last heartbeat on 2026-12-05 20:39 WIB. Wulan has two registered devices, one reporting on 2026-12-08 09:55 WIB and another last reporting on 2026-12-07 16:51 WIB. All last reports showed zero pending and blocked; stale devices require manual local queue verification. Telemetry cannot prove all devices are empty. Live RPC definitions and grants must be audited before writing migration. Webhook secret rotation remains urgent and separate. This document does not install SQL or change production behavior.
