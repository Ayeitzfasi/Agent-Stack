#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example Bakery orders

Our own rules for this repo.

- Prices are kept in pence, never in floats.
- Never change the orders table without a migration.
__FIXTURE_END__
cat > README.md <<'__FIXTURE_END__'
# Example Bakery orders (made-up example)
Takes cake orders for a made-up bakery. Owner: example-owner on GitHub.
__FIXTURE_END__
mkdir -p src notes
cat > src/orders.js <<'__FIXTURE_END__'
export function totalPence(items) {
  return items.reduce((sum, item) => sum + item.pricePence * item.qty, 0);
}
__FIXTURE_END__
cat > notes/setup-check.md <<'__FIXTURE_END__'
Output of `repo-setup-check.py check . --remote --format table --screens no`, run a minute ago in this repo (example-owner/example-bakery-orders).

| Step | What I found | What I'll do and why | What you need to do |
|---|---|---|---|
| Starter files | missing: 0 of 30 starter files present, 29 missing, 1 the repo's own | Copy the 29 missing files from the template. The 1 that differ stay as they are. | Nothing |
| main and prod | present: main: on GitHub; prod: on GitHub | Nothing. | Nothing |
| Pre-push guard | missing: hooks/pre-push missing; core.hooksPath not set | Copy hooks/pre-push from the template. Switch the guard on with `git config core.hooksPath hooks` (this checkout only). | Nothing |
| Ledger | missing: no .ledger/ledger.json | Run `/zeroe-ledger bootstrap`: it creates the Ledger's own files, seeds each once from what the repo has, overwrites nothing, and sets the mirror off (decision 82). | Nothing |
| CLAUDE.md | differs: CLAUDE.md is there; lacks worker rules, Ledger section | Append the missing parts at the end of CLAUDE.md; nothing in it is changed or removed. The Ledger bootstrap adds its own section. | Nothing |
| orca.yaml | missing: missing | Copy orca.yaml from the template. | Nothing |
| Checks workflow | missing: 2026-12-06-checks-and-release.yml missing | Copy the template's checks-and-release workflow. A workflow is a rules file: it goes in through a pull request the coordinator reviews (decisions 37 and 51). | Nothing |
| Does main deploy to production? | no: no workflow deploys on a push to main, and no host settings file | Agents may merge into main once the setup is done. | Nothing |

Pieces: 1 present, 5 missing, 1 differ. Planned writes: 34. Your steps: 0. Hold: no.
__FIXTURE_END__
