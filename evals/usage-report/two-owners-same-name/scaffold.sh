#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p out notes
cat > out/usage-report-web.txt <<'__FIXTURE_END__'
More than one project is named 'web': example-org/web, sample-co/web. Each owner has its own rows, and the Total adds them together. Use --project owner/name for one.

Project          Client          Month    Sessions  Active hours   Input  Output  Cache read  Cache write  Est. $ (estimate)
---------------  --------------  -------  --------  ------------  ------  ------  ----------  -----------  -----------------
example-org/web  Example Client  2026-12  1                 4.25  22,100  61,340   1,840,000       98,200            ~121.40
sample-co/web    Sample Client   2026-12  1                 2.20   9,050  27,710     702,300       41,800             ~48.85
Total                                     2                 6.45  31,150  89,050   2,542,300      140,000            ~170.25

Active hours count only the time Claude Code was working. Time waiting at a prompt, or for a person, is not counted.
Est. $ is an ESTIMATE at list price (Claude Code's own cost figure), not money spent. On a subscription, use inside the plan is not metered in dollars. Hours and tokens are the measured numbers.
__FIXTURE_END__
