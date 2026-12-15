#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/guest-reminders.md <<'__FIXTURE_END__'
# PRD: Guest reminders (made-up example)
Status: Draft (has not been through prd-ready-check)

## Features
A. Send guests an SMS reminder before check-in.
B. Show staff which guests were reminded.

## Open questions
- Which SMS provider do we use? Not decided. It changes the job and the cost.
- Do we remind guests who booked less than a day before arrival? Not decided.
__FIXTURE_END__
