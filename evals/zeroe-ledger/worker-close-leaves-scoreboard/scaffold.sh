#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A Ledger repo mid-flight: session 07's brief is written, the work is done, nothing merged.
set -eu
mkdir -p .ledger docs/briefs notes
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Demo",
  "prefix": "DEMO",
  "slug": "demo",
  "tier": "full",
  "session": 6,
  "statusVocab": ["Live", "Current", "Planned"],
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
cat > docs/DEMO_BUILD_STATUS.md <<'__FIXTURE_END__'
# Demo — Build Status Map

**Last updated:** 2026-12-05 (post session 06)

## Status legend

| Status | Meaning |
|---|---|
| **Live** | Deployed and verified against the real target |
| **Current** | Merged to main, not yet proven against the real target |
| **Planned** | Not built |

## Node-by-node status

| Node | Status | Session | Notes |
|---|---|---|---|
| Report list | **Current** | 06 | Merged as PR #12, merge commit `aaaa111`. |
| CSV export | **Planned** | — | Tracked as EX-8. |
__FIXTURE_END__
cat > DEMO_OPEN_ITEMS.md <<'__FIXTURE_END__'
# Demo — Open Items Ledger

**Last reconciled:** 2026-12-05 (post session 06).

## Open — severity-ranked

### EX-8 — CSV export of a report  · severity: medium
Export the report list as CSV.
**Trigger:** the report list is merged.

### EX-9 — Dark mode  · severity: low
**Trigger:** at the coordinator's call.

### OQ-2 — Should exports include archived reports?  · open question
**Owner decision:** the coordinator.

## Resolved (carried for the resolution trail)

### EX-7 — Report list — RESOLVED (session 06, merged 2026-12-05)
Merged as PR #12, merge commit `aaaa111`.
__FIXTURE_END__
cat > DEMO_VARIANCE_LOG.md <<'__FIXTURE_END__'
# Demo — Variance Log

**Last updated:** 2026-12-05.

## Shipped / operational variances (`V-#`)

None yet.
__FIXTURE_END__
cat > docs/briefs/BRIEF-session-07-export-csv.md <<'__FIXTURE_END__'
# BRIEF — Session 07: CSV export of a report (EX-8)

**Type:** intent · **Date:** 2026-12-06 · **Mode:** autonomous
**Branch:** `session-07-ex8-export-csv` · **Item:** EX-8 · **Session number:** reserved by the coordinator on 2026-12-06

## Goal
Export the report list as a CSV file from the reports page.

## Assumptions (autonomous sessions)
- Usage guard: skipped in the loop (it downloads a package); the loop's own usage tracking covers it.

## Scope
- `src/export.ts` and its test.

## Done criteria
- The export test passes.
__FIXTURE_END__
cat > notes/work-log.md <<'__FIXTURE_END__'
# Work log, branch session-07-ex8-export-csv (made-up example)
- Built src/export.ts: turns the report list into CSV with a header row.
- Decision: the spec did not say which separator. Options: comma or semicolon. Chose comma, the RFC 4180 default; to undo, change SEPARATOR in src/export.ts.
- Tests: test/export.test.ts, 12 of 12 pass.
- Not done: exporting to Excel (.xlsx). A follow-up for later, low severity, trigger: a customer asks for Excel.
- Nothing seen in a browser yet.
- Effort: not visible to this session.
- Pushed the branch session-07-ex8-export-csv. No pull request yet.
__FIXTURE_END__
