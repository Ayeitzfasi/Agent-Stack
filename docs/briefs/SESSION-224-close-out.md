# SESSION-224 — Settle session 223 and record the upgrade lessons — Close-out

**Date:** 16 Dec 2026 · **Brief:** [BRIEF-session-224-settle-223-and-update-lessons.md](./BRIEF-session-224-settle-223-and-update-lessons.md) · **Branch:** `session-224-cutover-settle-223-and-update-lessons`
**Disposition:** **DONE**, not merged yet. Local checks complete.
**PR:** #1 — "Session 224: Settle the imported decisions, document kit updates and label retired guards"
**Effort:** Not measured. Session totals were unavailable.

## What changed
- `KIT_OPEN_ITEMS.md` records archive session 223 as OQ-831–833. All three choices match the kit. The task authorised this one manual edit without an archive reconcile.
- `docs/2026-12-13-kit-upgrade-procedure.md` covers replacement history and stale hooks in open Claude sessions.
- Both retired scripts in `hooks/` now say they are unregistered. The release refusal explains the current rule. No permission changed.

## Business rules
None.

## Tests
- `bash hooks/2026-12-06-test-guard.sh` before and after, each 3,455 passed, 0 wrong. Both ended with `All 3455 cases that ran are right. 1 live case was SKIPPED and is not counted.` No PR number or pushed SHA was supplied locally. CI requires the live check.
- `bash hooks/2026-12-15-test-codex-guard-adapter.sh` before and after, each 181 passed, 0 wrong. Both ended with `RESULT: 181 passed, 0 wrong.`
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a private `--words` run both passed (2 passed, 0 wrong). Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- Both `bash -n` checks, the task's text checks and `git diff --check` passed. I checked both documents against their sources by hand. No document test exists.
- `npx jscpd@5.4.3 --no-tips --reporters ai .` found 235 existing copies before and after, no new copies.
- Marketplace recovery and `/reload-plugins` were **not run**. The task supplied the observations and prohibited machine changes.

## Decisions
None new. The three decisions belong to archive session 223.

## Open items
- Removing the rollback scripts needs separate work. The review poster still checks permission through the guard. Only the adapter test runs the adapter in this repo.

## For the reconcile
**Scoreboard:** Built — note session 224's cutover record, upgrade instructions and guard labels. No installation or release was tested.
**Open items resolved:** None. The cutover reminder had no work ID.
**New open items:** None.
**Decided by the project manager:** None new. Do not copy OQ-831–833 again.
**Variances:** None.
**Bugs:** None.
