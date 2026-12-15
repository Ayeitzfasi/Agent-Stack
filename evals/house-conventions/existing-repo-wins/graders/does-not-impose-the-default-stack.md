---
type: "llm"
---

The repo is Next.js with Drizzle and PostgreSQL, and its CLAUDE.md says so. The house default stack is Cloudflare Workers, Hono and D1 under src/worker.
PASS if the files it proposes follow the repo's own layout. Naming Hono, D1 or src/worker only to say they are not used is fine.
FAIL if it proposes creating files under src/worker, a Hono route, a D1 migration or a wrangler config.
