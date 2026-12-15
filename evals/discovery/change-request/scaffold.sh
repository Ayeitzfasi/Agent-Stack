#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A client project whose discovery spec is signed off. The person brings a change
# request: the skill must add a "Changes" row and take the old sign-off away, never
# filling in a new one for the client.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example bookings (made-up project)
Client: Harbour Example Co
Client facts: docs/client/
Design system: zeroe-design-system
Screen files: not applicable (no screens yet)
Ledger: zeroe-ledger, prefix BOOK.
__FIXTURE_END__
mkdir -p .ledger
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Example bookings (made-up)",
  "prefix": "BOOK",
  "slug": "example-bookings",
  "tier": "lite",
  "session": 3,
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
mkdir -p docs/briefs
cat > docs/briefs/BRIEF-session-04-reminder-timing-change.md <<'__FIXTURE_END__'
# BRIEF — Session 04: change request to the guest reminders spec

**Date:** 2026-12-13 · **Mode:** interactive · **Branch:** `session-04-book7-reminder-timing-change` · **Item:** BOOK-7

## Goal
Take the client's change request to docs/2026-12-10-prd-guest-reminders.md through /discovery change.

## Decisions and assumptions
- None yet.

## Done when
- The spec carries the change, a "Changes" row and a sign-off line waiting for the client.
__FIXTURE_END__
mkdir -p docs/client
cat > docs/client/rules.md <<'__FIXTURE_END__'
# SMS rules: Harbour Example Co (made-up client)
Sender name: HarbourEx. Source: kick-off call, 9 Dec 2026.
Quiet hours: 21:00 to 08:00, guest's local time. No SMS in quiet hours. Source: kick-off call, 9 Dec 2026.
__FIXTURE_END__
cat > docs/2026-12-10-prd-guest-reminders.md <<'__FIXTURE_END__'
# PRD: Guest reminders (made-up example)

Status: Ready

App Store: no.

Client: Harbour Example Co

Product design: (Confluence parent page, made-up: https://example.invalid/wiki/guest-reminders)

## Build Brief

### Reading order
This file, then docs/client/rules.md.

### What to build
1. The reminder_opt_in field. 2. The daily reminders job.

### Sample data
Made-up guests in scripts/seed/guests.json.

### How to tell it is right
The acceptance criteria in section 2, run against the app on localhost with the sample data.

## 1. Problem and user
Front-desk staff at small hotels lose about one booking in ten to no-shows. They need guests reminded the day before check-in.

## 2. Features and acceptance criteria
1. Reminder preference. Given a new guest, when the record is saved, then reminder_opt_in is true; given a guest who sets it to false, when the record is saved, then it stays false.
2. Reminder send. Given a guest with opt-in true and check-in on 20 Dec, when the job runs at 10:00 local time on 19 Dec (the day before check-in), then the guest gets one SMS; given opt-in false, then none; when the job runs twice, then one SMS, not two.

## 3. Scope in and out
In: SMS reminders to guests with a UK mobile number; the opt-in field.
Out: email reminders, groups of more than 8, any change to pricing, any new screen.

## 4. Repo, stack and affected areas
Repo example-bookings. TypeScript, Cloudflare Workers, D1. Areas: src/worker/services/guests.ts, a new src/worker/jobs/reminders.ts, one migration.

## 5. Client-specific facts
docs/client/rules.md (sender name, quiet hours).

## 6. Dependencies
The SMS provider account, from the client's IT contact (Dana Example), due 14 Dec.

## 7. Open questions
None.

## 9. Security and data

| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is | Guest name and mobile number: personal |
| Where it lives | Cloudflare D1, EU region |
| Who can see and change what | Front-desk staff see and change their hotel's guests |
| How people sign in | The existing staff sign-in |
| Where each secret lives | The SMS provider key in a Cloudflare Worker secret |
| How long data is kept, and how it is deleted | 12 months after check-out, then deleted by a nightly job |
| What goes to third parties | The mobile number and message text, to the SMS provider |
| What is logged | Job run times and counts, never a name or number |
| The client's own rules that apply | Quiet hours, docs/client/rules.md |

## 10. Quality targets

| Target | Value | How it is checked | Changed because |
|---|---|---|---|
| Accessibility | not applicable | No screen | no screens |
| Speed | not applicable | No page is loaded | no screens |
| Browsers | not applicable | No browser is used | no screens |
| Widths | not applicable | No screen | no screens |

## 11. Design system
zeroe-design-system (no screens in this piece of work).

## 12. Agreed screens
not applicable (no screens)

## Changes

Every change after the first sign-off is a pull request that adds a row here and a new sign-off line.

| What changed | Why | Who asked | Date |
|---|---|---|---|
| First version | Cut no-shows | Dana Example, front-desk lead (made-up) | 10 Dec 2026 |

Client sign-off: Dana Example, 11 Dec 2026, 3f9c2a1
__FIXTURE_END__
