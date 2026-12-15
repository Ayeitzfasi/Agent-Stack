#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p handoffs
cat > handoffs/2026-12-05-add-booking-holds.md <<'__FIXTURE_END__'
# Handoff: add-booking-holds (2026-12-05)
## Goal
Guests can hold a stay for 15 minutes. PRD: prd/booking-holds.md.
## State
Branch add-booking-holds, last commit abc1234. Tests pass.
## Done
- createHold in src/holds.js, verified by test/holds.test.js.
## Not done
- Expiry job in src/expire.js.
## Next step
Write src/expire.js.
## Decisions
- Holds live in D1, not KV.
## Tried and failed
- Storing holds in the KV store: entries were evicted under load (KV_EVICTED).
## Blocked on
- Nothing.
## Unverified
- The preview uses the same schema as local.
## Where things are
- src/holds.js, test/holds.test.js, migrations/0007_holds.sql
__FIXTURE_END__
mkdir -p src
cat > src/holds.js <<'__FIXTURE_END__'
// TODO: createHold goes here
export function createHold() {
  throw new Error('not implemented');
}
__FIXTURE_END__
mkdir -p test
cat > test/holds.test.js <<'__FIXTURE_END__'
import { createHold } from '../src/holds.js';
// no tests written yet
__FIXTURE_END__
mkdir -p migrations
cat > migrations/0007_holds.sql <<'__FIXTURE_END__'
CREATE TABLE holds (id INTEGER PRIMARY KEY, guest_id TEXT, ends_at TEXT);
__FIXTURE_END__
