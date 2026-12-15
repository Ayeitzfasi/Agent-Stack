#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p out
cat > out/usage-report.txt <<'__FIXTURE_END__'
No usage numbers match. The receiver saves them in /Users/example/.zeroe-agentic/usage; is telemetry on and the receiver running?
__FIXTURE_END__
