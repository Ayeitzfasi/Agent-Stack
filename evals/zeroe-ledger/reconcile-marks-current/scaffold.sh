#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# main just after session 07's merge: its brief and close-out are in, the shared files
# still say what they said before.
set -eu
mkdir -p .ledger docs/briefs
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

## One-line summary

The report list is merged and Current. The CSV export is Planned.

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

### OQ-1 — Paginate the report list?  · RESOLVED (session 06)
Yes, 50 per page.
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
**Branch:** `session-07-ex8-export-csv` · **Item:** EX-8

## Goal
Export the report list as a CSV file from the reports page.
__FIXTURE_END__
cat > docs/briefs/SESSION-07-close-out.md <<'__FIXTURE_END__'
# SESSION-07 — CSV export of a report (EX-8) — Close-out

**Type:** outcome · **Date:** 2026-12-06 · **Brief:** [`BRIEF-session-07-export-csv.md`](./BRIEF-session-07-export-csv.md)
**Branch:** `session-07-ex8-export-csv`

**Disposition:** **DONE**, not merged yet.

**PR:** #14 — "feat(export): CSV export of a report"
**Effort:** not measured; not visible to this session.

## What was built — the arc
- `src/export.ts`: the report list as CSV with a header row.

## Decisions & assumptions
- **`new-oq-1` — which separator?** Options: comma or semicolon. Choice: comma. Reason: the RFC 4180 default. How to undo: change `SEPARATOR` in `src/export.ts`.

## Evidence
- `test/export.test.ts`: 12 of 12 pass.
- Not seen in a browser.

## Known gaps / still open
- Excel export: `new-1` below.

## For the reconcile

**Scoreboard:**
- CSV export → **Current** once reconciled with the merge commit. Evidence: 12 of 12 tests pass; not seen in a browser.

**Open items resolved:** EX-8

**New open items:**
- `new-1` — Export to Excel (.xlsx) · severity: low. Some users may want a spreadsheet file. **Trigger:** a customer asks for Excel.

**Decided by the project manager:** `new-oq-1`

**Variances:** none

**Bugs:** none

## What's next
EX-9, dark mode.
__FIXTURE_END__
