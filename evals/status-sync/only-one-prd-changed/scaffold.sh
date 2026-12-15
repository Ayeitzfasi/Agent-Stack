#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prds
cat > prds/booking-holds.md <<'__FIXTURE_END__'
<!-- status-block -->
Status as of 2026-12-04
Current step: Build
Open pull requests: none
Needs you: nothing
Next: worker builds the hold rules
<!-- /status-block -->

# PRD: Booking holds (made-up example)
Guests can hold a stay for 15 minutes.
__FIXTURE_END__
mkdir -p prds
cat > prds/staff-rota.md <<'__FIXTURE_END__'
<!-- status-block -->
Status as of 2026-12-04
Current step: Ready check
Open pull requests: none
Needs you: nothing
Next: run the ready check
<!-- /status-block -->

# PRD: Staff rota export (made-up example)
Managers can export next week's rota as a spreadsheet.
__FIXTURE_END__
cat > events.csv <<'__FIXTURE_END__'
project,prd,task,step,actor,outcome,link,time
example-bookings,booking-holds,hold-rules,Build,worker-3,started,https://example.invalid/pr/12,2026-12-04T10:00
__FIXTURE_END__
mkdir -p pipeline
cat > pipeline/this-run.md <<'__FIXTURE_END__'
# What happened in this project manager run (2026-12-06)
- PRD booking-holds (project example-bookings), task hold-rules: moved from Build to QA at 2026-12-06T09:40 by worker-3. Outcome: build and checks passed. Link: https://example.invalid/pr/12
- Pull request 12 is open, round 2 of review.
- Waiting on the owner: choose the SMS provider (asked 2026-12-05).
- Next: the QA reviewer runs on PR 12.
__FIXTURE_END__
