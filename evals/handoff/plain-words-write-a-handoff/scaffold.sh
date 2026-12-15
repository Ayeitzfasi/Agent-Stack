#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p notes
cat > notes/session-log.md <<'__FIXTURE_END__'
# Session log, branch add-class-waitlist
Goal: members can join the waitlist for a full class (PRD: prd/class-waitlist.md).
- Added joinWaitlist in src/waitlist.js. Checked: test/waitlist.test.js, 4 of 4 pass.
- Not done: giving the opened place to the first member on the list.
- Last commit 1a2b3c4 on add-class-waitlist, pushed. No pull request yet.
__FIXTURE_END__
