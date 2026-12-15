#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/guest-reminders.md <<'__FIXTURE_END__'
# PRD: Guest reminders (made-up example)
Status: Ready (prd-ready-check passed 2026-12-05; plan-eng-review approved 2026-12-05)

Stack: TypeScript, Cloudflare Workers, D1. Repo zeroe-example-bookings.

## Features
A. Staff screen. Staff see, for each guest arriving tomorrow, whether a reminder was sent. Criteria: the screen lists tomorrow's arrivals; each row shows sent, not sent or opted out; an empty day shows "No arrivals tomorrow".
B. Reminder send. A job texts each opted-in guest at 10:00 the day before check-in. Criteria: opted-in guest gets one SMS; opted-out gets none; running the job twice sends once. Needs the opt-in field and the sent-log table from feature C.
C. Reminder data. A reminder_opt_in column on guests (default true) and a reminders_sent table. Criteria: migration applies on a fresh database; a new guest defaults to opted in.
__FIXTURE_END__
