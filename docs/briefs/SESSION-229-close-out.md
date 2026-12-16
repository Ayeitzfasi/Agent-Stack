# SESSION-229 — Align merge guidance with core rule 8 — Close-out

**Date:** 2026-12-16 · **Brief:** [BRIEF-session-229-align-merge-rule.md](./BRIEF-session-229-align-merge-rule.md) · **Branch:** `session-229-kit658-align-merge-rule`
**Disposition:** **DONE**, not merged yet. The loop's coordinator still handles this pull request.
**PR:** #6 — "Session 229: Align starter and skill merge guidance with core rule 8"
**Effort:** Not measured. No session time or token totals available.

## What changed
- `templates/project/CLAUDE.md` and `templates/project/README.md` distinguish worker handoff from hands-on work and name who can prepare a release.
- `skills/house-conventions/SKILL.md` and `skills/revert-task/SKILL.md` point to rule 8 when there is no coordinator run.
- `docs/2026-12-13-security-control-map.md` and `docs/2026-12-15-codex-skill-map.md` scope merge-check to the loop while keeping exact-head checks and human release control.

## Business rules
None. Decision 120 already defines these permissions.

## Tests
Each script below ran before and after. Each had zero failures both times. The last lines were identical across the two runs.

- `bash skills/adopt-repo/2026-12-12-test-repo-setup-check.sh` passed 57 → 57. Last line `57 passed, 0 failed`.
- `bash hooks/2026-12-12-test-core-rules.sh` passed 43 → 43. Last line `core rules hook: 43 passed, 0 failed`.
- `bash skills/2026-12-12-test-skill-options.sh` passed 102 → 102. Last line `skill options: 102 passed, 0 failed`.
- `bash templates/2026-12-12-test-template-checks.sh` passed 82 → 82. Each run skipped one ShellCheck check because the tool was absent. Last line `All checks passed.`
- `bash skills/coordinate/2026-12-06-test-coordinate.sh` passed 1,591 → 1,591. Lines 4084–4086 pin the starter CI and worker reporting instructions. Last line `All checks passed.`

Both required greps and `git diff --quiet origin/main -- hooks bots .github` passed. Two temporary repos used the new-project template copy and the adopt-repo append plan with a missing README. Both lacked rule 8 before and contained it after. The JSON check recognised the rules without proposing another write to CLAUDE.md. Local instructions survived adoption. No live project or merge was needed.

- `npx jscpd@5.4.3 --no-tips --reporters ai .` exited 0 twice. 235 matches (3.3%) before and after. The existing starter and worker rules match shortened. No new copies. Last lines `time: 143.287ms` and `time: 170.373ms`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` passed, as did the repeat with `--words` and a private list. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`

**Not run** by the owner's decision of 16 Dec 2026

- `claude plugin eval . --case 'house-conventions-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`
- `claude plugin eval . --case 'revert-task-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`

## Decisions
- `new-oq-1` — Does the root CLAUDE.md need an exception? Its coordinator rules govern this repo's run. Leave it alone to avoid implying an optional handoff here. Revisit if those lines become general project rules.
- `new-oq-2` — Is scoping the starter's stop line enough? The earlier CI paragraph also told every reader to leave the pull request open. Scoped that handoff to Orca workers too so the two instructions agree. Remove the qualifier if the paragraph moves into a worker-only section.

## Open items
Existing working rules in adopted repos stay intact. An older copy may need an owner-approved refresh. Ledger guidance for Contract changes and migration remains outside this task.

## For the reconcile
**Scoreboard:** Built — starter and skill guidance now reflects decision 120. Exercised locally with two temporary repos.
**Open items resolved:** KIT-658, the scoped wording follow-up to session 225.
**New open items:** None.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`.
**Variances:** None.
**Bugs:** None beyond the wording covered by KIT-658.
