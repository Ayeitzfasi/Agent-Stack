# SESSION-250 — Count drafts as unfinished — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-250-watch-workers-draft.md](./BRIEF-session-250-watch-workers-draft.md) · **Branch:** `session-250-kit698-watch-workers-draft`
**Disposition:** DONE, not merged yet. Reviews and final CI follow on the pull request.
**PR:** #33 — “Session 250: Count open drafts as work in progress in watch-workers (KIT-698)”
**Effort:** Active time and tokens unmeasured because the worker has no session meter.

## What changed
- `skills/watch-workers/SKILL.md` step 7 checks the draft flag before deciding what a stopped worker still needs to do. The installed `gh pr view --help` lists the number argument and `isDraft` field.

## Business rules
- Worker completion: An open draft is work in progress. Completion requires a ready pull request and `worker_done` (`skills/watch-workers/SKILL.md`).

## Tests
- `grep -n 'isDraft\|draft' skills/watch-workers/SKILL.md` passed 1, 0 wrong. Three matches, last line ``95:   - An open draft (`isDraft: true`) is work in progress.``
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a private repeat with `--words /dev/stdin` passed 2, 0 wrong. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed 1 scan, 0 errors. It found 231 existing copies (3.1%), including the unchanged options at lines 6–12. Last line `time: 154.469ms`.
- `bash skills/coordinate/2026-12-12-test-stuck-workers.sh` passed 101, 0 wrong. Last line `All checks passed.`
- `bash hooks/2026-12-06-test-guard.sh` and `bash skills/coordinate/2026-12-06-test-coordinate.sh` not run locally per task. CI handles suite selection.
- `claude plugin eval . --case 'watch-workers-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` not run by owner instruction.

## Decisions
- `new-oq-1` — Should the watcher nudge a worker that reported a draft or leave it to the coordinator? Keep the no-message rule for settled or reported dispatches. Step d already returns drafts to the same worker, so a second message could duplicate that work. Remove the step d referral if that responsibility moves to the watcher.

## Open items
No live stopped worker was exercised. The pull request records the trial timings.

## For the reconcile
- Scoreboard — Record the watch-workers completion rule under Built after merge.
- Open items resolved — KIT-698.
- Decided by the project manager — `new-oq-1`.
- New open items, variances and bugs — none.
