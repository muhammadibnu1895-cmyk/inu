# Source Code Protection — stage 1
Audit 2026-12-07: repository is public; index.html is approximately 397 KB of source text, with 18 inline script blocks, external Supabase and XLSX scripts, and inline event handlers. SQL operations and historical commits are also public.
## Deployment gates
- Preserve current production deployment until a separate build passes the existing browser regression suite.
- Use pinned minifier dependencies; initially disable identifier mangling and property renaming. Preserve global handlers, script order, version markers, service worker scope and cache semantics.
- Build an allowlisted public artifact; exclude ops, supabase, docs, tests, source maps and original source. Verify manifest, icons, CNAME and service worker dependencies.
- Run the same browser regressions against the built artifact; verify login, queue persistence, auto update, push, reports and dark/mobile layouts.
- Obfuscation is optional after baseline minification passes. It is not an authorization boundary.
- Private source repository and public deployment separation require owner approval and verification of Pages plan/domain settings. Previously public history cannot be made secret retroactively.
- Never embed service role keys or webhook secrets in client assets. Audit exposed history and rotate actual exposed credentials if found.
- Keep rollback to the last verified deployment available.
No production deployment or repository visibility changes in this stage.
