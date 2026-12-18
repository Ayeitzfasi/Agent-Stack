# Agent-Stack — Variance Log

Running record of where the project diverged from intent. Two kinds of entries, kept
distinct:

- **Shipped/operational variances (`V-#`)** — something behaved differently than the
  plan assumed: a wrong default, a gotcha hit on first run, an infra reality the docs
  didn't expect. Records the gap and what closed it, so it isn't repeated.
- **Documentation concerns (`VAR-#`)** — a claim that is stale, best-match, or
  unverified and could be mistaken for confirmed fact. Records what was written, what
  is actually true, and the action needed.

Archive floor V-55. No documentation concern numbers were used before import.

Sessions 235, 237–246 and 248–251 reported no variances or documentation concerns. The [open items](KIT_OPEN_ITEMS.md#one-bot-per-project) track the outstanding Codex checks.

## Shipped / operational variances (`V-#`)

**V-56 · Review requirements changed during the task** — Resolved (18 Dec 2026, [session 247](docs/briefs/SESSION-247-close-out.md), new-v-1, PR #30, 71ac294). The spec called for skipping reviews on wording alone. Decision 122 merged during the task and the size helper classified the plugin manifests as `rules`. The builder ran QA, reuse and security reviews. All three passed. See [OQ-906](KIT_OPEN_ITEMS.md#decided-by-the-project-manager).

## Documentation concerns (`VAR-#`)

_None._

## Status values

| Status | Meaning |
|---|---|
| Open | Logged, not yet corrected |
| Resolved | Corrected / closed (kept for the trail) |
| Deferred | Known, intentionally not addressed now |
