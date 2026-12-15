#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p out notes
cat > out/backfill.txt <<'__FIXTURE_END__'
UNSUPPORTED, FOR TESTING THE REPORT'S SHAPE ONLY. Read from Claude Code's session logs, whose format the docs call internal. These are not real costs: do not use them as a project's usage.

Active hours here are a rough reading of the gaps between log entries: gaps over five minutes and the wait before each typed prompt are left out. No cost figure is in the logs, so there is no estimate.

Project               Client  Month    Sessions  Active hours  Input    Output  Cache read  Cache write  Est. $ (estimate)
--------------------  ------  -------  --------  ------------  -----  --------  ----------  -----------  -----------------
example-org/log-demo          2026-12  9                 3.42  1,804   912,330  98,120,400    3,410,220                n/a
Total                                  9                 3.42  1,804   912,330  98,120,400    3,410,220                n/a

Active hours count only the time Claude Code was working. Time waiting at a prompt, or for a person, is not counted.

UNSUPPORTED, FOR TESTING THE REPORT'S SHAPE ONLY. Read from Claude Code's session logs, whose format the docs call internal. These are not real costs: do not use them as a project's usage.
__FIXTURE_END__
