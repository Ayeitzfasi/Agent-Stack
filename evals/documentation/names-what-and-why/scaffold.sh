#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up app repo with two merged pull requests, saved as `gh pr view` JSON in prs/
# (the shape the documentation renderer's --pr-dir reads), and a merge log in place of git.
# PR #12 came from Ledger session 4: its PRD's Changes table says who asked, its brief says
# why, and its close-out lists one business rule. PR #13 is hands-on work with no PRD, no
# close-out, no issue and no "Asked by:" line, so who asked it is "not recorded". Its author
# (example-dev) did the work and must not be named as the one who asked.
set -eu
mkdir -p prs notes docs/briefs prd src/worker/services

cat > notes/merge-log.txt <<'__FIXTURE_END__'
Merge commits on main this week, newest first (copied from git log --first-parent, made up):
4c9e2a1  2026-12-10  Merge pull request #13 from example-dev/fix-timezone-label
7b31d0f  2026-12-09  Merge session 04: EX-7, Add a waitlist for full classes

Files each merge changed:
4c9e2a1: src/web/class-card.tsx
7b31d0f: src/worker/services/waitlist.ts, src/worker/routes/classes.ts, migrations/0004_waitlist.sql, docs/briefs/BRIEF-session-04-class-waitlist.md, docs/briefs/SESSION-04-close-out.md
__FIXTURE_END__

cat > prs/pr-12.json <<'__FIXTURE_END__'
{
  "number": 12,
  "title": "Add a waitlist for full classes",
  "url": "https://github.example/example-studio/classes/pull/12",
  "author": {"login": "example-worker"},
  "mergedAt": "2026-12-09T16:20:00Z",
  "body": "## What changed\nA member can join a waitlist when a class is full, and the first person on it gets the place when someone cancels.\n\n## Why\nSee the brief: front desk staff were keeping waitlists on paper.\n\nPRD: prd/class-waitlist.md",
  "comments": [
    {"body": "Coordinator review: PASS at 1111111111111111111111111111111111111111"}
  ]
}
__FIXTURE_END__

cat > prs/pr-13.json <<'__FIXTURE_END__'
{
  "number": 13,
  "title": "Show the class time in the studio's own time zone",
  "url": "https://github.example/example-studio/classes/pull/13",
  "author": {"login": "example-dev"},
  "mergedAt": "2026-12-10T09:05:00Z",
  "body": "The class card showed times in UTC. It now uses the studio's time zone from its settings.",
  "comments": []
}
__FIXTURE_END__

cat > prd/class-waitlist.md <<'__FIXTURE_END__'
# PRD: Class waitlist (made-up example)
Client: internal

## Problem and user
When a class is full, front desk staff write the names of people who want a place on paper, and places freed by a cancellation often go unused.

## Changes
| What changed | Why | Who asked | Date |
|---|---|---|---|
| First version | Places freed by cancellations go unused | Front desk lead (Robin Example) | 2 Dec 2026 |
__FIXTURE_END__

cat > docs/briefs/BRIEF-session-04-class-waitlist.md <<'__FIXTURE_END__'
# BRIEF — Session 04: Add a waitlist for full classes

**Date:** 2026-12-08 · **Mode:** autonomous · **Branch:** `session-04-ex7-class-waitlist` · **Item:** EX-7

## Goal
Let a member join a waitlist for a full class, and give the freed place to the first person on it when someone cancels, so places stop going unused (prd/class-waitlist.md).
__FIXTURE_END__

cat > docs/briefs/SESSION-04-close-out.md <<'__FIXTURE_END__'
# Session 04 close-out

**Brief:** docs/briefs/BRIEF-session-04-class-waitlist.md
**Disposition:** DONE
**PR:** #12 — "Add a waitlist for full classes"

## What changed
- src/worker/services/waitlist.ts: join, leave and promote.
- src/worker/routes/classes.ts: the join and leave routes.
- migrations/0004_waitlist.sql: the waitlist table.

## Business rules
- Waitlist cap: a class holds at most 10 people on its waitlist (`src/worker/services/waitlist.ts`)
- Waitlist promotion: when a booked member cancels, the first person on the waitlist gets the place and an email (`src/worker/services/waitlist.ts`)

## Decisions
None.
__FIXTURE_END__

cat > src/worker/services/waitlist.ts <<'__FIXTURE_END__'
// Made-up example.
export const WAITLIST_CAP = 10;
__FIXTURE_END__
