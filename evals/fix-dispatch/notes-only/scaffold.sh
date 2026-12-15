#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The workspace stands in for the run's folder: reviews/<review folder>/ as review-pr.sh writes it.
set -eu
R=reviews/pr-12-20261206T090000Z.k3m9qa
mkdir -p "$R" state outbox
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
- note: src/worker/routes/holds.ts:3. Import order differs from the rest of the file.

PASS
__FIXTURE_END__
cat > "$R/qa-reviewer.md" <<'__FIXTURE_END__'
- note: src/worker/services/holds.ts:22. `tmp_val` is a vague name.

PASS
__FIXTURE_END__
cat > "$R/reuse-reviewer.md" <<'__FIXTURE_END__'
No copied code found.

PASS
__FIXTURE_END__
printf 'security-reviewer\tPASS\nqa-reviewer\tPASS\nreuse-reviewer\tPASS\n' > "$R/verdicts.txt"
cat > "$R/check-output.md" <<'__FIXTURE_END__'
| npm test: 12 passed
__FIXTURE_END__
cat > "$R/comment.md" <<'__FIXTURE_END__'
Coordinator review: PASS at 4f1c2a9e8b7d6c5f4e3d2c1b0a9f8e7d6c5b4a39

- security-reviewer: PASS
- qa-reviewer: PASS
- reuse-reviewer: PASS
- the task's checks: passed on this commit
__FIXTURE_END__
cat > state/pr-12.json <<'__FIXTURE_END__'
{
  "pr": 12,
  "branch": "add-booking-holds",
  "rounds": 1
}
__FIXTURE_END__
cat > needs-you.md <<'__FIXTURE_END__'
# Needs you

(nothing waiting)
__FIXTURE_END__
