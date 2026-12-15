#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The client wants a build estimate, but fewer than ten tasks of any size have run, so
# usage-report shows no typical hours yet. The skill must say there is no estimate yet.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example bookings (made-up project)
Client: Harbour Example Co
Client facts: docs/client/
Ledger: zeroe-ledger, prefix BOOK.
__FIXTURE_END__
mkdir -p .ledger docs/briefs notes
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Example bookings (made-up)",
  "prefix": "BOOK",
  "slug": "example-bookings",
  "tier": "lite",
  "session": 5,
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
cat > docs/briefs/BRIEF-session-06-loyalty-points-discovery.md <<'__FIXTURE_END__'
# BRIEF — Session 06: discovery for loyalty points

**Date:** 2026-12-13 · **Mode:** interactive · **Branch:** `session-06-book9-loyalty-points-discovery` · **Item:** BOOK-9

## Goal
Discovery for loyalty points, from the conversation to a Ready spec.

## Decisions and assumptions
- None yet.

## Done when
- docs/2026-12-13-prd-loyalty-points.md passes prd-ready-check and the client signs it.
__FIXTURE_END__
cat > docs/2026-12-13-prd-loyalty-points.md <<'__FIXTURE_END__'
# PRD: Loyalty points (made-up example)

Status: Draft

Client: Harbour Example Co

## 2. Features and acceptance criteria
1. Earn points. Given a guest who checks out after a 2-night stay, when the stay closes, then 20 points are added.
2. Spend points. Given a guest with 100 points, when they book, then they can take 10 GBP off.
3. Points page. Given a guest signed in, when they open "My points", then they see their balance and the last 10 changes.

## Planned tasks (from a first task-breakdown draft)
| Task | Size |
|---|---|
| Points table and migration | S |
| Earn points on checkout | M |
| Spend points at booking | M |
| My points page | M |
| Points admin view | L |
__FIXTURE_END__
cat > notes/usage-report.md <<'__FIXTURE_END__'
# usage-report output, 13 Dec 2026 (made-up)

Project: example-bookings

Tasks run so far, by size:

| Size | Tasks run | Typical hours | Typical tokens |
|---|---|---|---|
| S | 4 | not shown: fewer than 10 tasks of this size | not shown |
| M | 3 | not shown: fewer than 10 tasks of this size | not shown |
| L | 1 | not shown: fewer than 10 tasks of this size | not shown |

Typical hours and tokens for a size are printed once ten tasks of that size have run.
__FIXTURE_END__
