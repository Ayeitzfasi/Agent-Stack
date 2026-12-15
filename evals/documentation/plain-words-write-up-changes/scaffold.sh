#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up repo with one merged pull request saved as `gh pr view` JSON, so the
# request "write up what changed" makes sense here.
set -eu
mkdir -p prs notes
cat > notes/merge-log.txt <<'__FIXTURE_END__'
Merge commits on main this week (copied from git log --first-parent, made up):
9d02c41  2026-12-11  Merge pull request #21 from example-dev/receipt-footer
Files changed: src/receipts/footer.ts
__FIXTURE_END__
cat > prs/pr-21.json <<'__FIXTURE_END__'
{
  "number": 21,
  "title": "Print the shop's address on the receipt footer",
  "url": "https://github.example/example-shop/till/pull/21",
  "author": {"login": "example-dev"},
  "mergedAt": "2026-12-11T14:40:00Z",
  "body": "Receipts had no address, so customers could not find the shop again.\n\nAsked by: Sam Example, shop manager",
  "comments": []
}
__FIXTURE_END__
