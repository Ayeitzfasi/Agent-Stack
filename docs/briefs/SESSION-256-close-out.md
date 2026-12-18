# SESSION-256 — Unchanged starter deploy job — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-256-merge-check-unchanged-starter.md](./BRIEF-session-256-merge-check-unchanged-starter.md) · **Branch:** `session-256-kit706-merge-check-unchanged-starter`
**Disposition:** DONE, not merged yet. The starter clears the focused checks.
**PR:** Pending
**Effort:** Not measured because active time and token totals are unavailable.

## What changed
- `skills/coordinate/2026-12-06-merge-check.sh` compares raw job and workflow header lines from the head commit with the installed starter.
- `skills/coordinate/2026-12-06-test-coordinate.sh` extends the whole-starter fixture with approval, mutation and template substitution cases.

## Business rules
- Starter merge permission: the coordinator can merge setup with the exact failing starter job and header when all other checks clear. A modified trigger in an existing workflow still goes to the owner (`skills/coordinate/2026-12-06-merge-check.sh`).

## Tests
- `bash -n skills/coordinate/2026-12-06-merge-check.sh` and `bash -n skills/coordinate/2026-12-06-test-coordinate.sh` passed 2, 0 wrong, silent.
- Focused Bash run using the coordinate suite's stub setup and the block from `# wf_pr <number>` through `merge-check only reads GitHub`. Before the change 107 passed, ending `2 wrong` on the two coordinator cases. Afterward 109 passed, ending `0 wrong`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a repeat with `--words` using local identity words outside Git passed 2, 0 wrong. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` and a repeat with `--baseline-from-ref origin/main --fail-on-new-clones 0` passed 2, 0 wrong. Both reported 231 existing copies, no new copies. Last lines were `time: 276.317ms` and `time: 788.910ms`.
- Full `bash skills/coordinate/2026-12-06-test-coordinate.sh` and `bash hooks/2026-12-06-test-guard.sh` not run locally by instruction. CI covers them. Skill evals not run by instruction.

## Decisions
- `new-oq-1` — How should the starter's prod triggers clear the top-level rule? Compare the complete header and deploy bytes instead of matching the whole file or ignoring triggers. This keeps custom checks eligible and rejects any difference in the protected lines. Only new files get the header exception. Remove that exception to require owner review of every added prod trigger.

## Open items
Full suites and independent reviews are recorded on the pull request.

## For the reconcile
**Scoreboard:** Coordinator merge policy → **Current** at reconciliation after merge. The focused cases cover both setup and owner referrals.
**Open items resolved:** KIT-706, including session 254's placeholder follow-up
**New open items:** None
**Decided by the project manager:** `new-oq-1`
**Variances:** None
**Bugs:** None
