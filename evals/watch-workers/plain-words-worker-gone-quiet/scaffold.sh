#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p orca
cat > orca/worker-read.txt <<'__FIXTURE_END__'
⏺ Bash(grep -rn "waitlist" src/)

 Do you want to proceed?
 ❯ 1. Yes
   2. No, and tell Claude what to do differently (esc)
__FIXTURE_END__
