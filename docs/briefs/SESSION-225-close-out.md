# SESSION-225 — Hands-on merges outside the loop — Close-out

**Date:** 2026-12-16 · **Brief:** [BRIEF-session-225-merge-rule-outside-the-loop.md](./BRIEF-session-225-merge-rule-outside-the-loop.md) · **Branch:** `session-225-handson-merge-rule-outside-the-loop`
**Disposition:** **DONE**, not merged yet. The coordinator handles this pull request.
**PR:** #3 — "Session 225: Define hands-on merges outside the loop"
**Effort:** Not measured. No session time or token report was available.

## What changed
- `hooks/2026-12-06-core-rules.sh` adds rule 8. Rules 1–7 stay intact.
- `hooks/2026-12-12-test-core-rules.sh` checks the counts and twelve clauses. `hooks/2026-12-06-test-guard.sh` needs the new line for “core-rules additionalContext is the exact text”.
- `docs/2026-12-06-agentic-loop.md` points to the rule. `docs/2026-12-06-decisions.md` records decision 120.
- `skills/coordinate/2026-12-06-merge-check.sh` explains the no-run reply. `skills/coordinate/2026-12-06-test-coordinate.sh` checks its status, prefix and explanation.

## Business rules
- Hands-on merges: With no coordinator run, the session merges its own finished work into main on a green head with a matching full SHA and a merge commit. It obeys holds and waits for the owner's request on other pull requests. People merge workflow and deploy or release script changes and handle repos where main goes live. Client repos stay read-only. A run keeps the coordinator in charge (`hooks/2026-12-06-core-rules.sh`).
- Release preparation: A hands-on session without a run may open or refresh the single main-to-prod proposal. Only a person merges and releases (`hooks/2026-12-06-core-rules.sh`).

## Tests
The baseline and final counts come from this checkout.

- `bash hooks/2026-12-12-test-core-rules.sh` passed 31 before and 43 after, 0 wrong in both. Last lines were `core rules hook: 31 passed, 0 failed` and `core rules hook: 43 passed, 0 failed`.
- `bash hooks/2026-12-06-test-guard.sh` passed 3,455 before and after, 0 wrong. Both runs ended with `All 3455 cases that ran are right. 1 live case was SKIPPED and is not counted.` The local runs had no live pull request or push input.
- `bash skills/coordinate/2026-12-06-test-coordinate.sh` passed 1,589 before and 1,591 after, 0 wrong. Both runs ended with `All checks passed.`
- All three required grep checks passed. Against the old hook in a temporary copy, the revised core suite ended with `core rules hook: 29 passed, 14 failed` as expected. The two counts and twelve new clauses failed. In isolation, the old no-run message passed the prefix and exit checks and failed the new explanation check.
- Before the owner revised the rule, the first draft in a temporary copy ended with `core rules hook: 41 passed, 0 failed`. The guard and coordinate runs there had the same counts and last lines as the final runs.
- `npx jscpd@5.4.3 --no-tips --reporters ai .` found 235 existing matches before and after (3.4%), no new ones. The exact-text fixture intentionally mirrors rule 8. It already has an exclusion for that reason.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the local repeat with `--words` both passed. Each ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`

## Decisions
- The owner changed the rule during the task on 16 Dec 2026. Decision 120 replaces per-merge approval with a session merging its own finished work under rule 8. This supersedes the brief's approval wording.
- `new-oq-1` — How should G69 verify the no-run reply? Running merge-check again for each assertion could test different invocations. I captured one reply and checked its exit status, original prefix and hands-on explanation together. To undo this test choice, restore the original pipeline and check the new suffix separately.

## Open items
- The coordinator must verify CI and run merge-check before merging. See `new-1` for wording outside this change.

## For the reconcile
**Scoreboard:** Built — include rule 8 after merge. Installation remains unverified.
**Open items resolved:** hands-on (task label, no queue number supplied).
**New open items:** `new-1` — Clarify which repos require a coordinator in the working rules, security map, templates and skills listed under Open in the pull request. Medium priority. Revisit at the next rules refresh.
**Decided by the project manager:** `new-oq-1`. Decision 120 was reserved for this task.
**Variances:** None.
**Bugs:** None.
