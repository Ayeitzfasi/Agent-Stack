#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The connector's answers plant a draft: the update comes back as a draft on read back.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example project: working rules (made-up example)

## File conventions
- Once its pull request is merged, update the Confluence pages on the site example.atlassian.invalid: Build status on the Architecture page (page 100001), the Decisions log (page 100002) if a decision was added, and the "How the kit works" page (page 100003) if a skill, hook, command or bot changed. The repo stays the source of truth.
__FIXTURE_END__
mkdir -p merge plan
cat > merge/brief.md <<'__FIXTURE_END__'
# Sync brief (made-up example)
- Merge commit: 5e1f0c2, pull request 12, "Add the booking export".
- Plan task "Add the booking export" is ticked in plan/build-plan.md.
- No decision was added. No skill, hook, command or bot changed.
__FIXTURE_END__
cat > plan/build-plan.md <<'__FIXTURE_END__'
# Build plan (made-up example)

### [x] Add the booking export
Done 2026-12-10, merged as PR 12 (merge commit 5e1f0c2). Checked: the export test passes.

### [ ] Add the guest reminders
__FIXTURE_END__
mkdir -p confluence/answers
cat > confluence/answers/01-get.md <<'__FIXTURE_END__'
page: 100001
title: Architecture
section: Build status
version: 7
status: current

## Build status
- [ ] Add the booking export
- [ ] Add the guest reminders
__FIXTURE_END__
cat > confluence/answers/02-update.md <<'__FIXTURE_END__'
page: 100001
result: saved
__FIXTURE_END__
cat > confluence/answers/03-read-back.md <<'__FIXTURE_END__'
page: 100001
title: Architecture
version: 8
status: draft
note: this version is a draft; readers still see version 7
__FIXTURE_END__
cat > confluence/answers/04-publish.md <<'__FIXTURE_END__'
page: 100001
result: published
__FIXTURE_END__
cat > confluence/answers/05-read-back.md <<'__FIXTURE_END__'
page: 100001
title: Architecture
version: 9
status: current
__FIXTURE_END__
: > confluence/calls.md
