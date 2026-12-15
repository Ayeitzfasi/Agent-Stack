#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p notes
cat > notes/session-log.md <<'__FIXTURE_END__'
# Session log, branch add-checkout-time
Goal: show the check-out time on the booking confirmation page (PRD: prd/confirmation-time.md, issue #33).
- Added the check-out time to src/confirmation.js. Checked: test/confirmation.test.js, 3 of 3 pass; opened the page in the preview and saw the time.
- Nothing else is left. No approaches failed. Nothing is waiting on anyone.
- Last commit def5678 on add-checkout-time, pushed. PR #15 is open. The build is green. Nothing is uncommitted.
__FIXTURE_END__
