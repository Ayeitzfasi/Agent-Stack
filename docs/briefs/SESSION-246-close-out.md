# SESSION-246 — Run the retired guard's tests only when the guard changes — Close-out

**Date:** 2026-12-18 · **Brief:** [`BRIEF-session-246-guard-tests-on-change.md`](./BRIEF-session-246-guard-tests-on-change.md) · **Branch:** `session-246-kit689-guard-tests-on-change`
**Disposition:** **DONE**, not merged yet. It changes a workflow, so the owner merges it.
**PR:** #29 — "Session 246: Run the retired guard's tests only when the guard changes"
**Effort:** not measured: this session cannot see its own usage totals.

## What changed
- `.github/workflows/2026-12-06-checks.yml`: the tests step works out which files the pull request or push changed (`git diff --no-renames --name-only`, against the merge's first parent or the push's earlier commit). It drops the guard test and the Codex guard adapter test from its shard when none of the ten guard inputs changed. When the run cannot tell what changed, they run. When they are skipped, the shard that holds the guard test's last part runs the test's live read itself. The header and step comments say so.
- `docs/briefs/`: this session's brief and close-out.

## Business rules
None

## Tests
- `bash -n hooks/2026-12-06-test-guard.sh`: 1 passed, 0 wrong. Last line: none; it exits 0 and prints nothing.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD`: 1 passed, 0 wrong (the first run flagged two quoted token references the change added; they are now unquoted). Last line: `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters silent .`: 1 passed, exit 0, no new clones. Last line: `Duplications detection: Found 234 exact clones with 2699(3.11%) duplicated lines in 632 (12 formats) files.`
- `bash -n` on the tests step's script, taken out of the workflow: 1 passed. A dry copy of that script (each test replaced by an echo, the live read by an echo), run in a scratch clone: 7 of 7 scenarios as intended. A pull request with no guard change skipped the guard test in guard-1 and guard-2 and the adapter test in rest, and guard-2 ran the live read. A pull request touching the guard test ran both halves and the adapter test. A push with no guard change skipped them. A push with an all-zero or unknown earlier commit, a pull request checkout that is not a merge, and a push touching the guard test ran them.
- `hooks/2026-12-06-test-guard.sh` and `hooks/2026-12-15-test-codex-guard-adapter.sh`: not run here, as the task says. CI runs them on the throwaway branch that touches the guard test.
- Private `--words` share scan: not run. No private words list was found outside Git on this Mac. The diff was read by hand for names, emails and home paths; it has none.

## Decisions
- `new-oq-1`: skipped or success? Options: skip the matrix legs at job level, or keep the jobs and skip only the guard scripts inside the step. Choice: keep the jobs, so they end as **success**. Reason: the shard-map validation, the script count and the live read still run in every shard, and the `checks` job keeps its rule that every job succeeded. Undo: revert the workflow change.
- `new-oq-2`: which files count as guard inputs? Choice: the guard, the adapter, their two tests, `skills/coordinate/2026-12-06-workspace.sh` (the guard sources it), `skills/coordinate/2026-12-11-profile.py` (the guard runs it), and what the guard test reads or runs: `hooks/hooks.json`, `hooks/2026-12-06-core-rules.sh`, `hooks/2026-12-06-session-register.sh`, `hooks/pre-push`. The workflow file is not one, so this pull request shows the skip. Reason: those are every repo file the two tests read. Undo: edit `guard_inputs` in the workflow.
- `new-oq-3`: how does the live read keep running? Choice: when the guard test is skipped, the shard that holds its last part runs the same read in the workflow step, with the same case name and token. Reason: the guard test cannot run that one case alone, and its file is out of scope. Undo: revert.
- `new-oq-4`: what if the change cannot be worked out? Choice: run the guard tests (a push with no earlier commit, a missing commit, a non-merge checkout, a failed diff, another event). Renames count both names. Undo: revert.

## Open items
- `new-1`: `skills/coordinate/2026-12-06-review-pr.sh` builds the reviewers' CI evidence from SHARD_MAP, so it still lists the guard test for guard-1 and guard-2 and the adapter test for rest when this change skips them. A requested review could treat them as run. Out of this task's file list.
- A later edit to the workflow alone does not run the guard tests (`new-oq-2`); the map validation still runs.

## For the reconcile
**Scoreboard:** the CI checks node → **Current** at the reconcile: the guard test and the adapter test run only when a guard input changes; the live read runs every time.
**Open items resolved:** KIT-689
**New open items:** `new-1` — Make the review CI evidence say when the guard tests were skipped · severity: low. A review could take a skipped guard test as run. **Trigger:** the next change to `skills/coordinate/2026-12-06-review-pr.sh`.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`, `new-oq-3`, `new-oq-4`
**Variances:** none
**Bugs:** none
