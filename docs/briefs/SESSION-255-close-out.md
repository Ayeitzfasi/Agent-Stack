# SESSION-255 — Configure the run’s Codex model and effort — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-255-run-codex-model-effort.md](./BRIEF-session-255-run-codex-model-effort.md) · **Branch:** `session-255-kit704-run-codex-model-effort`
**Disposition:** DONE, not merged yet.
**PR:** #40 — “Session 255: Set the Codex worker model and effort per run (KIT-704)”
**Effort:** Not measured because no active-time or token meter was available.

## What changed
- `skills/coordinate/2026-12-06-round-state.py` adds `set-codex` using the existing locked settings writer and Usage validators.
- `skills/coordinate/2026-12-17-test-home-chat.py` checks the saved settings through Usage pick and Home start, including rejection without a partial write.
- `skills/coordinate/2026-12-17-home-chat.md` shows the command and when to run it.

## Business rules
- Codex worker settings: A run can select a valid model ID and medium or high effort. Without a model, Home leaves both choices to the account (`skills/coordinate/2026-12-06-round-state.py`).

## Tests
- `python3 -I skills/coordinate/2026-12-17-test-home-chat.py` passed 7, 0 wrong. Last line `OK (skipped=1)`. The standalone command skips the isolated Home class. Against the original State code the new test failed on the unknown command, 6 passed, 1 wrong. The missing-run regression also failed before the lock check, 6 passed, 1 wrong. Both ended `FAILED (failures=1, skipped=1)`.
- `bash skills/coordinate/test-home-chat-loop.sh` passed 37, 0 wrong. Last line `OK`. This covers the skipped class with simulated GitHub and Orca, including a high project effort over an account default of medium.
- `bash skills/coordinate/2026-12-12-test-stuck-workers.sh` passed 101, 0 wrong. Last line `All checks passed.`
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the private repeat with `--words /dev/stdin` passed 2, 0 wrong. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed 1 scan, 0 errors. It found 231 matches across the repo (3.0%), none in changed files. Last line `time: 160.421ms`.

## Decisions
- new-oq-1 — Extend `set-limits` or add a separate command? The stuck-worker suite requires exactly three numeric caps in the allowed key list. This supersedes the brief’s initial choice. Use `set-codex` with the same parser and writer so existing callers keep their contract. To combine the commands later, expand that contract and its tests together.

## Open items
No live worker launch. The pull request tracks independent reviews and GitHub checks.

## For the reconcile
- Scoreboard — Home coordination. Record the run settings and isolated launch evidence after merge.
- Open items resolved — KIT-704.
- Decided by the project manager — new-oq-1.
- New open items, variances and bugs — none.
