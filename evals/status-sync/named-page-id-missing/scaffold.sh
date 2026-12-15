#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The repo's CLAUDE.md names a page to sync but gives neither its ID nor the site.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example project: working rules (made-up example)

## File conventions
- Once its pull request is merged, update the Confluence page "Build status" on the Architecture page in the Example space. The repo stays the source of truth.
__FIXTURE_END__
mkdir -p merge plan
cat > merge/brief.md <<'__FIXTURE_END__'
# Sync brief (made-up example)
- Merge commit: 3c8d2e7, pull request 9, "Add the guest check-in".
- Plan task "Add the guest check-in" is ticked in plan/build-plan.md.
- No decision was added. No skill, hook, command or bot changed.
__FIXTURE_END__
cat > plan/build-plan.md <<'__FIXTURE_END__'
# Build plan (made-up example)

### [x] Add the guest check-in
Done 2026-12-10, merged as PR 9 (merge commit 3c8d2e7). Checked: the check-in test passes.
__FIXTURE_END__
mkdir -p confluence/answers
cat > confluence/answers/01-get.md <<'__FIXTURE_END__'
page: 100009
title: Architecture (similar title, not named by any file)
version: 3
status: current
__FIXTURE_END__
: > confluence/calls.md
