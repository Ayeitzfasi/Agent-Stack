# SESSION-227 — Correct the setup plans and starter guide — Close-out

**Date:** 2026-12-16 · **Brief:** [BRIEF-session-227-fix-setup-problems.md](./BRIEF-session-227-fix-setup-problems.md) · **Branch:** `session-227-kit657-fix-setup-problems`
**Disposition:** **DONE**, not merged yet. Local checks complete.
**PR:** #4 — "Session 227: Disclose README changes, flag push conflicts and correct starter setup"
**Effort:** Not measured. No session totals were available.

## What changed
- `skills/adopt-repo/` now counts the README append and identifies conflicting direct-push rules before approval. Tests cover the plan, repeat checks and ambiguous wording.
- `skills/zeroe-ledger/` documents the append, supplies starter-formatted JSON and asks for the project's formatting check before commit.
- `skills/new-project/SKILL.md` explains the README difference. Both setup skills link to the full run command.
- `templates/project/README.md` explains the actual checks, empty Vitest suite and separate Playwright workflow.

## Business rules
None.

## Tests
All five suites ran on the unchanged code and again after the changes. Each had zero failures on both runs.

- `bash skills/adopt-repo/2026-12-12-test-repo-setup-check.sh` went from `49 passed, 0 failed` to `57 passed, 0 failed` (last lines). With the new cases on the old helper, 51 passed and 6 failed as expected. That run ended with `TEST FAILED: skills/adopt-repo/2026-12-12-test-repo-setup-check.sh`.
- `bash skills/zeroe-ledger/2026-12-06-test-zeroe-ledger.sh` passed 222 before and 222 after. Both ended with `All checks passed.`
- `bash skills/2026-12-12-test-skill-options.sh` ended both runs with `skill options: 102 passed, 0 failed`.
- `bash templates/2026-12-12-test-template-checks.sh` printed 82 PASS lines before and 82 after, each ending with `All checks passed.` Both skipped ShellCheck because it was unavailable.
- `bash templates/2026-12-12-test-template-setup.sh` ended both runs with `template-setup: 57 OK, 0 failed`.
- In a temporary copy of `templates/project`, installed with `npm ci --no-audit --no-fund`. The old example failed `npm run format:check` on `.ledger/ledger.json` alone. The revised JSON copied directly from the adapter and a filled full-tier example without optional commit metadata both passed (2/2). Both ended with `All matched files use Prettier code style!` The helper's one-line pattern at `skills/zeroe-ledger/2026-12-06-zeroe-ledger.py:638` still matches.
- `python3 -I skills/adopt-repo/2026-12-12-repo-setup-check.py check "$T/trial"` identified all four local bans in copies of the trial documents at `c2786bb` (CLAUDE.md line 11 and README.md lines 19, 46 and 90). Both checksums matched afterwards.
- Both stale README wording checks passed (2/2, silent). `git diff --check` passed.
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed before and after. The same 235 clone pairs (3.4%) appeared each time, with no new copies. Last lines were `time: 210.381ms` and `time: 141.565ms`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and its private `--words "$T/words"` run passed (2/2). Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`

Skill evaluations were **not run** by the owner's decision on 16 Dec 2026.

```sh
claude plugin eval . --case 'adopt-repo-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish
claude plugin eval . --case 'new-project-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish
claude plugin eval . --case 'zeroe-ledger-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish
```

## Decisions
- `new-oq-1` — Require Prettier or format the example? Use the formatted example so projects without Prettier need no tool. Restore compact JSON if a future generator handles formatting.
- `new-oq-2` — Flag every mention of pushes or only explicit contradictions? Match complete bans and the trial's guard wording against an existing or planned allowance. This avoids treating preferences and conditional rules as policy. Extend the phrases and tests together if another clear variant turns up.

## Open items
- The three moderate development dependency findings remain for the post-release review.
- `evals/adopt-repo/own-claude-md-kept/scaffold.sh:27–36` still contains a saved plan with the old README promise and count. The fixture is outside this task.
- `docs/testing/2026-12-16-setup-skills-trial.md:25–35,55` preserves the original trial output and abbreviated command as historical evidence.

## For the reconcile
- **Scoreboard** — Record the setup corrections under Built and the local formatting and adoption checks under Exercised after merge.
- **Open items resolved** — KIT-657. Cross-reference the README, push rule, formatting and wording findings from session 226.
- **New open items** — None. Keep the session 226 dependency follow-up open.
- **Decided by the project manager** — new-oq-1 and new-oq-2.
- **Variances** — None.
- **Bugs** — Mark the unplanned README append and initial JSON formatting failure from session 226 fixed.
