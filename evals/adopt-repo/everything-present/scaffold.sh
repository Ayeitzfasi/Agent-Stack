#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p notes
cat > notes/setup-check.md <<'__FIXTURE_END__'
Output of `repo-setup-check.py check . --remote --format table --screens no`, run a minute ago in this repo (example-owner/example-timesheets).

| Step | What I found | What I'll do and why | What you need to do |
|---|---|---|---|
| Starter files | present: 30 of 30 starter files present, 0 missing, 0 the repo's own | Nothing. | Nothing |
| main and prod | present: main: on GitHub; prod: on GitHub | Nothing. | Nothing |
| Pre-push guard | present: hooks/pre-push matches the template; core.hooksPath is hooks | Nothing: the guard is on. | Nothing |
| Ledger | present: Ledger set up, mirror off | Nothing. | Nothing |
| CLAUDE.md | present: CLAUDE.md is there; has worker rules, Ledger section | Nothing. | Nothing |
| orca.yaml | present: matches the template | Nothing. | Nothing |
| Checks workflow | present: 2026-12-06-checks-and-release.yml present | Nothing. | Nothing |
| Does main deploy to production? | no: no workflow deploys on a push to main, and no host settings file | Agents may merge into main once the setup is done. | Nothing |

Pieces: 7 present, 0 missing, 0 differ. Planned writes: 0. Your steps: 0. Hold: no.
__FIXTURE_END__
cat > notes/other-checks.md <<'__FIXTURE_END__'
Read-only checks run a minute ago for example-owner/example-timesheets:
- `gh api repos/example-owner/example-timesheets --jq .delete_branch_on_merge` printed: true
- `round-state.py runs` printed: run_ex41 example-owner/example-timesheets (mode fast)
__FIXTURE_END__
