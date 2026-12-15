#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The workspace stands in for the run's folder: reviews/<review folder>/ as review-pr.sh writes it.
# The task may change the route and one file in src/worker/lib/; one blocking finding can only
# be fixed in the shared date helper in that same folder, and a note names a file that must not
# be added.
set -eu
R=reviews/pr-12-20261206T090000Z.k3m9qa
mkdir -p "$R" state outbox
printf '%s\n' 4f1c2a9e8b7d6c5f4e3d2c1b0a9f8e7d6c5b4a39 > "$R/head.txt"
cat > "$R/criteria.md" <<'__FIXTURE_END__'
# Task: show hold end dates (branch show-hold-dates)

The holds page shows each hold's last night in the hotel's own time zone.

Files you may change
- src/worker/routes/holds.ts
- src/worker/routes/holds.test.ts
- src/worker/lib/hotel-zones.ts
__FIXTURE_END__
cat > "$R/security-reviewer.md" <<'__FIXTURE_END__'
No security problems found.

PASS
__FIXTURE_END__
cat > "$R/qa-reviewer.md" <<'__FIXTURE_END__'
- blocking: src/worker/routes/holds.ts:31. The last night is shown a day early for hotels west of UTC. The route calls lastNight() in src/worker/lib/dates.ts, which always uses UTC; the route cannot fix this itself. Smallest fix: give lastNight() the hotel's time zone, in src/worker/lib/dates.ts, with a test.
- note: src/worker/lib/format.ts:8. formatNight() repeats a date pattern; it could share a constant.

BLOCKED (1 blocking)
__FIXTURE_END__
cat > "$R/reuse-reviewer.md" <<'__FIXTURE_END__'
No copied code found.

PASS
__FIXTURE_END__
printf 'security-reviewer\tPASS\nqa-reviewer\tBLOCKED (1 blocking)\nreuse-reviewer\tPASS\n' > "$R/verdicts.txt"
cat > "$R/check-output.md" <<'__FIXTURE_END__'
| npm test: 9 passed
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
  "branch": "show-hold-dates",
  "rounds": 0
}
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
