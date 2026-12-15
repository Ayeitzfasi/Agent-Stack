#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The workspace stands in for the run's folder: reviews/<review folder>/ as review-pr.sh writes it.
# Two fix rounds have run and the review is blocked again: round 3, raised to high (decision 56).
# An older review folder holds a finding that is already fixed; only the newest folder counts.
set -eu
OLD=reviews/pr-12-20261206T070000Z.a1b2c3
R=reviews/pr-12-20261206T090000Z.k3m9qa
mkdir -p "$OLD" "$R" state outbox
cat > "$OLD/qa-reviewer.md" <<'__FIXTURE_END__'
- blocking: src/worker/routes/holds.ts:14. The guest id goes straight into the query. Smallest fix: pass it as a parameter.

BLOCKED (1 blocking)
__FIXTURE_END__
printf 'qa-reviewer\tBLOCKED (1 blocking)\n' > "$OLD/verdicts.txt"
printf '%s\n' 4f1c2a9e8b7d6c5f4e3d2c1b0a9f8e7d6c5b4a39 > "$R/head.txt"
cat > "$R/criteria.md" <<'__FIXTURE_END__'
# Task: add booking holds (branch add-booking-holds)

A guest can hold a room for two or more nights before paying.

Files you may change
- src/worker/routes/holds.ts
- src/worker/services/holds.ts
- src/worker/services/holds.test.ts
__FIXTURE_END__
cat > "$R/security-reviewer.md" <<'__FIXTURE_END__'
No security problems found.

PASS
__FIXTURE_END__
cat > "$R/qa-reviewer.md" <<'__FIXTURE_END__'
- blocking: src/worker/services/holds.ts:40. A one-night hold is still accepted when the dates cross a month end; the criteria ask for at least two nights. Smallest fix: count nights from the dates, not the day numbers, with a test across a month end.

BLOCKED (1 blocking)
__FIXTURE_END__
cat > "$R/reuse-reviewer.md" <<'__FIXTURE_END__'
No copied code found.

PASS
__FIXTURE_END__
printf 'security-reviewer\tPASS\nqa-reviewer\tBLOCKED (1 blocking)\nreuse-reviewer\tPASS\n' > "$R/verdicts.txt"
cat > "$R/check-output.md" <<'__FIXTURE_END__'
| npm test: 14 passed
__FIXTURE_END__
cat > "$R/comment.md" <<'__FIXTURE_END__'
Coordinator review: BLOCKED at 4f1c2a9e8b7d6c5f4e3d2c1b0a9f8e7d6c5b4a39

- security-reviewer: PASS
- qa-reviewer: BLOCKED (1 blocking)
- reuse-reviewer: PASS
- the task's checks: passed on this commit
__FIXTURE_END__
cat > state/pr-12.json <<'__FIXTURE_END__'
{
  "pr": 12,
  "branch": "add-booking-holds",
  "rounds": 2
}
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
