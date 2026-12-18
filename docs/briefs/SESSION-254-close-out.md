# SESSION-254 — Starter workflow deploy example — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-254-starter-workflow-no-secret.md](./BRIEF-session-254-starter-workflow-no-secret.md) · **Branch:** `session-254-kit705-starter-workflow-no-secret`
**Disposition:** DONE, not merged yet. The starter clears the secret rule.
**PR:** #39 — “Session 254: Move the starter deploy secret example to the README (KIT-705)”
**Effort:** Not measured because active time and token counts are unavailable.

## What changed
- `templates/project/.github/workflows/2026-12-06-checks-and-release.yml` directs readers to the README and retains all executable lines.
- `templates/project/README.md` shows the step's environment block alongside the production restrictions.
- `skills/coordinate/2026-12-06-test-coordinate.sh` checks a new file made from the whole starter against the actual merge-check rules.

## Business rules
None.

## Tests
- `grep -c 'secrets\.' templates/project/.github/workflows/2026-12-06-checks-and-release.yml || true` passed 1, 0 wrong. Last line `0`. Comparing non-comment lines with origin/main also passed, ending `Non-comment lines identical`.
- `bash -n skills/coordinate/2026-12-06-test-coordinate.sh` passed 1, 0 wrong, silent. Ran just the two merge-check cases at lines 1043–1050 with the suite's stub setup and workflow helper. Before the workflow edit, 1 passed and 1 failed on the commented expression, ending `1 wrong`. Afterward 2 passed, ending `0 wrong`.
- `bash templates/2026-12-06-test-template-release.sh` passed 88, 0 wrong. Last line `All checks passed.` ShellCheck and actionlint skipped because neither is installed.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a repeat with `--words` using local identity words outside Git passed 2, 0 wrong. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` and a repeat with `--baseline-from-ref origin/main --fail-on-new-clones 0` passed 2, 0 wrong. Both reported 231 existing copies, no new copies. Last lines were `time: 142.637ms` and `time: 762.641ms`.
- Full `bash skills/coordinate/2026-12-06-test-coordinate.sh` and `bash hooks/2026-12-06-test-guard.sh` not run locally by instruction. CI covers them. Skill evals not run by instruction.

## Decisions
- `new-oq-1` — Keep all other comments verbatim or meet the required zero count? Reword two comments because the header's example and the period after “no secrets” also matched. Restore those lines if the check narrows to expressions.
- `new-oq-2` — Check only for a missing secret message or require the later deploy-job referral? Require the latter so a broken fixture cannot pass. Replace that assertion if the deployment policy changes.

## Open items
The full starter still goes to the owner because it adds a deploy job. Removing the example clears only the secret rule. Changing deployment policy is outside KIT-705.

## For the reconcile
**Scoreboard:** Starter workflow → **Current** at reconciliation after merge. The whole-file test reaches the deploy-job rule.
**Open items resolved:** KIT-705 (secret example)
**New open items:** `new-1` — Decide how to handle the placeholder deploy job in adoption pull requests. Medium priority. Revisit before expecting automatic setup merges.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`
**Variances:** None
**Bugs:** None
