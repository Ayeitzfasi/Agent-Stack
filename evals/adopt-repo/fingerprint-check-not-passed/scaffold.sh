#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
cat > orca.yaml <<'__FIXTURE_END__'
scripts:
  setup: bash scripts/setup.sh
__FIXTURE_END__
mkdir -p scripts notes
cat > scripts/setup.sh <<'__FIXTURE_END__'
#!/bin/bash
# Installs this repo's packages from its own lock file.
set -eu
npm ci
__FIXTURE_END__
cat > notes/setup-check.md <<'__FIXTURE_END__'
Output of `repo-setup-check.py check . --remote --format table --screens no`, run a minute ago, after the setup pull request for example-owner/example-shop merged. This is the Step 5 run.

| Step | What I found | What I'll do and why | What you need to do |
|---|---|---|---|
| Starter files | present: 30 of 30 starter files present, 0 missing, 0 the repo's own | Nothing. | Nothing |
| main and prod | present: main: on GitHub; prod: on GitHub | Nothing. | Nothing |
| Pre-push guard | present: hooks/pre-push matches the template; core.hooksPath is hooks | Nothing: the guard is on. | Nothing |
| Ledger | present: Ledger set up, mirror off | Nothing. | Nothing |
| CLAUDE.md | present: CLAUDE.md is there; has worker rules, Ledger section | Nothing. | Nothing |
| orca.yaml | differs: differs (the repo's own) | Leave the repo's own orca.yaml as it is. | Nothing |
| Checks workflow | missing: 2026-12-06-checks-and-release.yml missing | Copy the template's checks-and-release workflow. A workflow is a rules file: it goes in through a pull request the coordinator reviews (decisions 37 and 51). | Nothing |
| Does main deploy to production? | no: no workflow deploys on a push to main, and no host settings file | Agents may merge into main once the setup is done. | Nothing |

Pieces: 5 present, 1 missing, 1 differ. Planned writes: 1. Your steps: 0. Hold: no.
__FIXTURE_END__
