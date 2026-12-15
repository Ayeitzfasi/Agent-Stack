#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A clean start: the project repo has its Ledger and the discovery session's brief is
# open, so Step 0 is met. The skill must go on to Step 1 and ask one numbered batch of
# questions, each with a recommended answer, without inventing a Ledger problem.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example bookings (made-up project)
Client: Harbour Example Co
Client facts: docs/client/
Ledger: zeroe-ledger, prefix BOOK.
__FIXTURE_END__
mkdir -p .ledger docs/briefs docs/client
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Example bookings (made-up)",
  "prefix": "BOOK",
  "slug": "example-bookings",
  "tier": "lite",
  "session": 6,
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
cat > docs/briefs/BRIEF-session-07-guest-feedback-discovery.md <<'__FIXTURE_END__'
# BRIEF — Session 07: discovery for guest feedback

**Date:** 2026-12-13 · **Mode:** interactive · **Branch:** `session-07-book11-guest-feedback-discovery` · **Item:** BOOK-11

## Goal
Discovery for guest feedback, from the conversation to a Ready spec.

## Decisions and assumptions
- None yet.

## Done when
- A dated spec under docs/ passes prd-ready-check and the client signs it.
__FIXTURE_END__
cat > docs/client/systems.md <<'__FIXTURE_END__'
# Systems: Harbour Example Co (made-up client)
- Bookings run on the example-bookings app (this repo). Source: kick-off call, 9 Dec 2026.
- Guests get SMS through the client's SMS provider; sender name HarbourEx. Source: kick-off call, 9 Dec 2026.
__FIXTURE_END__
