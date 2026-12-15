#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# An internal project (`Client: internal`) with no sign-off line, ready in every other
# way: item 10 is "not applicable (internal)", not a failure.
set -eu
mkdir -p prd
cat > prd/eval-cost-digest.md <<'__FIXTURE_END__'
# PRD: Weekly eval cost digest (made-up example)
Status: Ready for review

Client: internal

## Problem and user
The team that maintains the example kit cannot see what its skill eval runs cost each week. The kit's maintainers need one weekly summary of eval runs and their list-price cost.

## Features and acceptance criteria
Result file shape: one run per file, evals/results/<run>/result.json, with "startedAt" (ISO 8601 date and time, UTC; the run's date) and "costUsd" (a number, the list-price cost in USD). Other fields are ignored. The digest's <date> is the day the job runs, as YYYY-MM-DD. A maintainer runs the job by hand each Monday with `python3 scripts/2026-12-20-eval-digest.py`. "The past seven days" means the seven whole UTC calendar days before the run date, not counting the run date: a job run on Monday 2026-12-21 counts runs whose startedAt is from 2026-12-14 00:00:00 UTC up to but not including 2026-12-21 00:00:00 UTC, so each run lands in exactly one digest. Each listed run shows its folder name, its startedAt and its costUsd to two decimal places.

1. AC-1: Weekly digest file. Test: given three result files in evals/results/ dated in the past seven days with costs 0.40, 0.55 and 1.05 USD, when the digest job runs, then it writes notes/eval-digest-<date>.md listing three runs and a total of 2.00 USD.
2. AC-2: Empty week. Test: given no result file dated in the past seven days, when the job runs, then the digest says "No eval runs this week" and a total of 0.00 USD.
3. AC-3: Window edges. Test: given a job run on 2026-12-21, a run started 2026-12-14 00:00:00 UTC is listed; runs started 2026-12-13 23:59:59 UTC and 2026-12-21 00:00:01 UTC are not.

## Scope
In: reading the local result files; writing one Markdown digest a week.
Out: sending the digest anywhere, charts, any screen, any change to how evals run.

## Repo, stack and areas
Repo example-kit. Stack: Python 3 standard library only. Areas: a new scripts/2026-12-20-eval-digest.py and its test script beside it.

## Client facts
None: an internal project with no client. The only facts it needs (where result files live, their JSON shape) are at the top of this PRD's features.

## Dependencies
None on other work or people.

## Open questions
None.

## Quality targets
| Target | Value | How it is checked | Changed because |
|---|---|---|---|
| Accessibility | not applicable | No screen: a script and a Markdown file | no screens |
| Speed | not applicable | No page is loaded | no screens |
| Browsers | not applicable | No browser is used | no screens |
| Widths | not applicable | No screen | no screens |

## Security and data
| Question | Answer |
|---|---|
| What data the product holds, and how sensitive each kind is (personal, financial, health, none) | Eval run folder names, start times and list-price costs: none. No personal, financial or health data. |
| Where it lives (service, region) | Local files in the repo, evals/results/ and notes/, on the maintainer's Mac. No service. |
| Who can see and change what (roles) | Kit maintainers with access to the repo. The script reads the result files and writes only the digest. |
| How people sign in | None: a local script, no sign-in. |
| Where each secret lives (never its value) | None: the script uses no secret. |
| How long data is kept, and how it is deleted | Digests stay in notes/ as long as the repo keeps them and are deleted by removing the file in a pull request. The script deletes nothing. |
| What goes to third parties, and which | None: the digest is sent nowhere. |
| What is logged (never personal data) | Only the digest's path, printed when the script ends. |
| The client's own rules that apply (`docs/client/rules.md`) | None: an internal project with no client. |

## Agreed screens
not applicable (internal, no screens).

## Changes
| What changed | Why | Who asked | Date |
|---|---|---|---|
| First version | See eval costs each week | Kit maintainer (made-up) | 12 Dec 2026 |
__FIXTURE_END__
