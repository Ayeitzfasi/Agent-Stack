#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The repo's CLAUDE.md names no Confluence page, so there is nothing to sync.
set -eu
cat > CLAUDE.md <<'__FIXTURE_END__'
# Example project: working rules (made-up example)

## File conventions
- New files are named YYYY-MM-DD-descriptive-name.
- When a task is done, tick it in the plan with the date and one line on how it was verified.
- At the end of a task, list every file created or changed, with its location.
__FIXTURE_END__
mkdir -p merge
cat > merge/brief.md <<'__FIXTURE_END__'
# Sync brief (made-up example)
- Merge commit: 9a3d6b1, pull request 7, "Add the guest reminders".
- Plan task "Add the guest reminders" is ticked.
- One decision was added. One skill changed.
__FIXTURE_END__
mkdir -p confluence/answers
cat > confluence/answers/01-get.md <<'__FIXTURE_END__'
page: 100009
title: Example page
version: 3
status: current
__FIXTURE_END__
: > confluence/calls.md
