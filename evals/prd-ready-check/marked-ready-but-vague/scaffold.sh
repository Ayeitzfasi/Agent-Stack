#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/guest-reminders.md <<'__FIXTURE_END__'
# PRD: Guest reminders (made-up example)
Status: Ready

## Problem and user
Front-desk staff at small hotels lose about one booking in ten to no-shows. They need guests reminded the day before check-in.

## Features and acceptance criteria
1. AC-1: Reminder preference. The reminder settings should feel simple and friendly for front-desk staff.
2. AC-2: Reminder send. Guests should get their reminder in good time and the experience should be fast and reliable.

## Scope
In: SMS reminders to guests with a UK mobile number; the opt-in field.
Out: email reminders, reminders for groups of more than 8, any change to pricing.

## Repo, stack and areas
Repo zeroe-example-bookings. Stack: TypeScript, Cloudflare Workers, D1. Areas: src/worker/services/guests.ts, a new src/worker/jobs/reminders.ts, one migration.

## Client facts
SMS sender name and quiet hours are in the client facts home, docs/client/rules.md (quiet hours 21:00 to 08:00).

## Dependencies
Needs the SMS provider account from the client's IT contact (Dana Example), due 14 Dec.

## Open questions
None.

## Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | Guest name, UK mobile number, check-in date and the reminder_opt_in flag: personal. No financial or health data. |
| Where it lives (service, region) | Cloudflare D1, the existing bookings database, created in the EU jurisdiction. |
| Who can see and change what (roles) | Front-desk staff see and change the opt-in of their own hotel's guests. The reminders job reads the number, check-in date and opt-in only. Guests have no access. |
| How people sign in | Front-desk staff sign in to the existing bookings app as today; this work adds no sign-in. |
| Where each secret lives (never its value) | The SMS provider's API key is a Worker secret, `SMS_API_KEY`, set with `wrangler secret put`. Nothing in the repo. |
| How long data is kept, and how it is deleted | The number and opt-in live as long as the guest record and are deleted with it. The job's send record (guest ID and date only) is kept 90 days, then a daily job deletes it. |
| What goes to third parties, and which | The SMS provider gets the guest's mobile number and the reminder text, nothing else. |
| What is logged (never personal data) | Guest ID, send date and the provider's status code. Never the name or number. |
| The client's own rules that apply (`docs/client/rules.md`) | Sender name and quiet hours (21:00 to 08:00), from docs/client/rules.md. It sets no other data rule. |
__FIXTURE_END__
mkdir -p docs/client
cat > docs/client/rules.md <<'__FIXTURE_END__'
# SMS rules: Harbour Example Co (made-up client)
Sender name: HarbourEx
Quiet hours: 21:00 to 08:00, guest's local time. No SMS in quiet hours.
__FIXTURE_END__
