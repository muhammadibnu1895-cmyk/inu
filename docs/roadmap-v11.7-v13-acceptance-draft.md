# INU POS V11.7–V13 Roadmap Acceptance Draft

Status: DRAFT — planning only; not implementation approval.
Base: main at 337c1a717ce8016a3f569e7046bac159da25a03d.
This document does not authorize production schema changes, transaction writes, secret changes, feature-flag changes, deployments, or merging.

## Delivery order and cross-release gates

Deliver strictly in order. A release cannot start implementation until the preceding release is accepted and stable. Each release requires: isolated branch; unit and integration tests with disposable fixtures; authorization/RLS tests; migration forward/rollback review where applicable; same-head-SHA CI; no production writes during validation; operator-visible rollback; and explicit release approval.

## V11.7 — Intelligent DevOps / Webhook

Scope: signed inbound webhook receiver, event normalization, idempotency, retry/backoff, dead-letter visibility, delivery audit, replay tooling, and operational runbooks.

Acceptance:
- Reject invalid signatures, stale timestamps, malformed payloads, and unauthorized event types.
- Idempotency key prevents duplicate side effects under concurrent delivery.
- Retries are bounded, exponential, observable, and do not reorder events without an explicit ordering contract.
- Dead-letter replay is permission-gated, audited, and dry-run capable.
- Secrets are stored only in approved secret storage; logs redact credentials and personal data.
- Contract tests cover duplicate, delayed, reordered, malformed, forged, and unavailable downstream events.

## V11.8 — Smart Monitoring / Remote Config

Scope: service/device health, freshness and lag indicators, alert thresholds, remote configuration with staged rollout and rollback.

Acceptance:
- Heartbeat freshness is distinct from device registration and queue depth.
- Alerts include source, timestamp, branch/device scope, severity, and actionable remediation.
- Remote config is schema-validated, versioned, signed or otherwise integrity-protected, and defaults safely offline.
- Percentage/branch/device rollout is bounded; rollback is immediate and auditable.
- No remote flag may silently enable PIN Guard or destructive behavior.
- Tests cover stale config, offline clients, invalid config, rollback, and conflicting updates.

## V11.9 — Smart Security / Fraud

Scope: risk signals, anomaly review queue, rate limits, session/device risk, immutable audit evidence, and human review.

Acceptance:
- Signals are explainable and traceable to source events; no opaque auto-block as the sole decision.
- False-positive review and appeal path exist.
- Sensitive fields are minimized and retention is configurable under approved policy.
- Security controls are server-enforced; client checks are never treated as authorization.
- Tests cover replay, privilege escalation, session expiry, device change, rate-limit bypass, and audit tampering.
- Fraud rules operate in shadow mode before any enforcement.

## V12 — Full Offline First

Scope: local-first read/write model, durable outbox, conflict detection/resolution, sync orchestration, schema/version migration, and recovery.

Acceptance:
- Transactions remain durable across reload, browser restart, network loss, and app update.
- Every mutation has a stable idempotency identifier and explicit sync state.
- Conflict policy is documented per entity; no silent last-write-wins for money or inventory.
- Queue retry is bounded and observable; blocked items retain payload and reason.
- Upgrade/downgrade and interrupted-sync tests prove no data loss.
- Device storage quota, encryption-at-rest limitations, and backup/export behavior are documented.

## V12.1 — Cash Reconciliation

Scope: cash drawer opening/closing, expected-vs-counted cash, QRIS settlement matching, variance workflow, and immutable reconciliation history.

Acceptance:
- Formula definitions for gross sales, refunds, voids, expenses, cash tender, QRIS tender, and settlement fees are approved before coding.
- Expected cash and expected QRIS are independently calculated and traceable to source records.
- Variance requires reason and authorized review; no automatic transaction mutation.
- Reconciliation is idempotent and period/branch scoped.
- Tests cover partial settlement, duplicate settlement, refund, void, cash expense, and offline-created sales.

## V12.2 — Inventory / Production

Scope: stock ledger, recipes/BOM, production batches, waste, transfers, stock counts, and branch/HO isolation.

Acceptance:
- Every stock movement has source, destination, actor, reason, timestamp, and immutable reference.
- Negative stock and backdating policy are explicit and permission-gated.
- Recipe yield, unit conversion, and rounding rules are approved.
- Production consumption and output reconcile to ledger movements.
- Tests cover concurrent sales, partial batches, spoilage, transfer in transit, count variance, and offline sync.
- Existing stock balances are not migrated or rewritten without a separately approved migration plan.

## V12.3 — Business Intelligence

Scope: branch comparison, sales/margin/cash/inventory trends, drill-down, export, and metric dictionary.

Acceptance:
- Each metric has a documented formula, source, timezone, inclusion/exclusion rules, and refresh timestamp.
- BI reads are role-scoped and do not expose cross-branch data to cashiers.
- Aggregates reconcile to authoritative source totals within approved tolerances.
- Exports preserve filters and audit who exported sensitive reports.
- Tests cover date boundaries, timezone, void/refund treatment, and branch isolation.

## V13 — AI Business Assistant

Scope: read-only natural-language business Q&A, cited summaries, anomaly explanations, and draft recommendations; action execution remains separately permissioned.

Acceptance:
- Default mode is read-only; no autonomous sale, refund, stock adjustment, payroll, or payment action.
- Every answer identifies source tables/reports, time range, branch scope, and freshness.
- Retrieval enforces the requesting user's existing authorization and row-level scope before model context is built.
- Sensitive data is minimized; prompts and outputs are protected from cross-tenant leakage and prompt injection.
- Recommendations distinguish observed facts from inference and expose uncertainty.
- Any future write/action capability requires a separate approval, explicit confirmation, least-privilege tool, audit log, and rollback design.
- Evaluation set covers arithmetic correctness, stale data, unsupported questions, prompt injection, access-boundary attacks, and hallucinated citations.

## Material decisions requiring owner approval before implementation

1. Webhook producers, event catalogue, signature scheme, retry limits, and retention.
2. Monitoring SLOs, heartbeat freshness windows, alert recipients, and escalation policy.
3. Fraud signal policy, review roles, data retention, and whether/when enforcement may begin.
4. Offline conflict policy for sales, cash, inventory, expenses, and payroll; device-loss recovery policy.
5. Cash/QRIS reconciliation formulas, settlement sources, fee handling, and close-period authority.
6. Inventory costing method (e.g. weighted average/FIFO), recipe units/yield, negative-stock and backdate policy.
7. BI metric definitions, branch visibility, export permissions, and retention.
8. AI provider/data-processing boundary, permitted data classes, retention, citation requirements, and whether any action tools may ever be enabled.
9. Rollout/rollback authority and required sign-off roles for every release.

## Explicit non-goals until separately approved

- No production schema or transaction changes.
- No enabling PIN Guard or changing security flags.
- No production backup-key or secret rotation.
- No production deployment, domain change, or main-branch push from this planning draft.
- No autonomous AI writes or financial/inventory actions.
- No use of Supabase Dev; production Supabase remains read-only during validation.
