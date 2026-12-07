# Protected production deployment
## Preconditions
- Protected Build and Bug Checker must succeed for the same commit.
- Verify the actual Pages source, custom domain, HTTPS and account plan in repository Settings before changing them.
- Inventory existing public routes (including bug-monitor.html, main.html and tes.html); preserve required routes or obtain owner approval to retire them. Current preview contains only the POS shell.
- Verify actual cashier PWA update, pending queue, login and push on a staging origin. Do not copy production credentials or transaction data to staging.
## Cutover
Use a GitHub Actions Pages deployment of the allowlisted obfuscated artifact, gated on successful tests for the exact commit. Do not deploy SQL, docs, original source, test fixtures or source maps. Preserve CNAME and PWA paths. Coordinate a version.json, runtime version and service worker cache bump before production cutover.
## Rollback
Retain the last verified artifact and current Pages source settings. If smoke checks fail, redeploy the last verified artifact or restore the previous Pages source. Use a new monotonically increasing release version if clients already received the failed release. Never clear cashier IndexedDB to force updates.
## Private source
Verify Pages eligibility and domain continuity before changing visibility. Obtain owner approval. Previously public history and browser-delivered code cannot be made secret retroactively.
No settings or production changes performed by this document.
