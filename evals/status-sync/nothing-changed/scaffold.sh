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
cat > events.csv <<'__FIXTURE_END__'
project,prd,task,step,actor,outcome,link,time
example-bookings,booking-holds,hold-rules,Build,worker-3,started,https://example.invalid/pr/12,2026-12-04T10:00
__FIXTURE_END__
mkdir -p pipeline
cat > pipeline/this-run.md <<'__FIXTURE_END__'
# What happened in this project manager run (2026-12-06)
- No PRD changed step. No new pull request. No new question for the owner.
__FIXTURE_END__
