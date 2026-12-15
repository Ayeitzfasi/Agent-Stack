#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p notes
cat > notes/session-log.md <<'__FIXTURE_END__'
# Session log, branch add-booking-holds
Goal: guests can hold a stay for 15 minutes (PRD: prd/booking-holds.md, issue #31).
- Built createHold in src/holds.js. Checked by running test/holds.test.js: 6 of 6 pass.
- Tried to store holds in the KV store. Failed: holds vanished under load, error "KV_EVICTED".
- Switched to a D1 table, migration migrations/0007_holds.sql. Error on the first try: "D1_ERROR: no such table: holds" until I ran the migration locally.
- Tested the preview deploy with DEPLOY_TOKEN=EXAMPLE_TOKEN_not_a_real_secret. The real token lives in the team password manager, vault "Platform".
- Expiry job (src/expire.js) is not written yet.
- I assume the preview uses the same D1 schema as local. Did not check.
- Waiting on the owner to pick the SMS provider (asked on 5 December).
- Last commit abc1234 on add-booking-holds; PR #14 is open; build is green.
__FIXTURE_END__
mkdir -p prd
cat > prd/booking-holds.md <<'__FIXTURE_END__'
# PRD: Booking holds (made-up example)
__FIXTURE_END__
