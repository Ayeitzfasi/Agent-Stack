#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# Numbers in use: 01-04 on main, 05 on a remote branch only, 06 on a branch, 07 reserved
# then abandoned. So the two reservations must be 08 and 09.
set -eu
mkdir -p .ledger docs/briefs notes state/ledger
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Demo",
  "prefix": "DEMO",
  "slug": "demo",
  "tier": "full",
  "session": 4,
  "statusVocab": ["Live", "Current", "Planned"],
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
for n in 01 02 03 04; do
  printf '# BRIEF — Session %s\n' "$n" > "docs/briefs/BRIEF-session-$n-task-$n.md"
  printf '# SESSION-%s — Close-out\n' "$n" > "docs/briefs/SESSION-$n-close-out.md"
done
cat > notes/branches.txt <<'__FIXTURE_END__'
$ git branch -a
* main
  session-06-ex7-filters
  remotes/origin/HEAD -> origin/main
  remotes/origin/main
  remotes/origin/session-06-ex7-filters

$ git ls-remote --heads origin
1111111111111111111111111111111111111111	refs/heads/main
2222222222222222222222222222222222222222	refs/heads/session-05-ex6-search
3333333333333333333333333333333333333333	refs/heads/session-06-ex7-filters
__FIXTURE_END__
cat > state/ledger/example-demo.json <<'__FIXTURE_END__'
{
  "repo": "example-demo",
  "reservations": [
    {
      "session": 7,
      "item": "EX-5",
      "slug": "settings-page",
      "branch": "session-07-ex5-settings-page",
      "reservedAt": "2026-12-05T10:00:00+00:00",
      "state": "abandoned",
      "reason": "pull request closed without merging"
    }
  ]
}
__FIXTURE_END__
