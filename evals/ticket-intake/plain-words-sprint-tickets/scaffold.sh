#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p tickets
cat > tickets/sprint-14.md <<'__FIXTURE_END__'
# Sprint 14 (made-up export, EXAMPLE board)
- EXAMPLE-101: Show a member's place on a class waitlist. Acceptance: the place number shows after joining.
- EXAMPLE-102: Email the member when a waitlist place opens. Acceptance: one email per opened place.
- EXAMPLE-103: Let studio staff remove a member from a waitlist. Acceptance: the member no longer shows on the list.
__FIXTURE_END__
