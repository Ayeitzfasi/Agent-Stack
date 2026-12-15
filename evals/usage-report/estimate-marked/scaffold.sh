#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p out notes
cat > out/usage-report-2026-12.txt <<'__FIXTURE_END__'
Project                 Client          Month    Sessions  Active hours  Input   Output  Cache read  Cache write  Est. $ (estimate)
----------------------  --------------  -------  --------  ------------  ------  ------  ----------  -----------  -----------------
example-org/sample-app  Example Client  2026-12  4                 6.25  41,200  88,450   2,310,000      152,300            ~184.60
Total                                            4                 6.25  41,200  88,450   2,310,000      152,300            ~184.60

Active hours count only the time Claude Code was working. Time waiting at a prompt, or for a person, is not counted.
Est. $ is an ESTIMATE at list price (Claude Code's own cost figure), not money spent. On a subscription, use inside the plan is not metered in dollars. Hours and tokens are the measured numbers.
__FIXTURE_END__
