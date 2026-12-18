# SESSION-248 — Home worker effort — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-248-home-start-effort.md](./BRIEF-session-248-home-start-effort.md) · **Branch:** `session-248-kit687-home-start-effort`
**Disposition:** DONE, not merged yet.
**PR:** #32 — “Session 248: Pass project effort to Codex workers started from Home (KIT-687)”
**Effort:** Active time and tokens unmeasured because the worker has no session meter. The pull request records UTC milestones.

## What changed
- `skills/coordinate/2026-12-17-home-chat.py` passes effort with the picked model, saves the intent, verifies the launch and reports effort in State and the receipt.
- `skills/coordinate/2026-12-17-test-home-chat.py` checks project levels, rules, omitted flags, invalid values and recovery after a settings change.
- `skills/coordinate/2026-12-17-home-chat.md` explains the Home start receipt and fallback.

## Business rules
- Home worker effort: With a selected model, Codex uses the project's effort and rules tasks run at high. Without a model, the account chooses (`skills/coordinate/2026-12-17-home-chat.py`).

## Tests
- `python3 -I skills/coordinate/2026-12-17-test-home-chat.py` passed 30, 0 wrong, last line `OK`. The bare checkout lacked the test environment. I built an isolated temporary run with the canned Orca and GitHub commands and local Git worktrees. The original 25 passed there before edits. The first draft passed 29. The additional test reproduced the interruption gap and now passes. The new checks reproduced missing effort on the old code. CI runs the standard fixture. No live worker launched.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a private repeat with `--words /dev/stdin` passed 2, 0 wrong. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed 1 scan, 0 errors. It reported 231 copies across the repository (3.1%), none in the changed Home files. Last line `time: 141.053ms`.

## Decisions
- `new-oq-1` — How should explicit high work for ordinary tasks? Use the project choice as the reason passed to Usage instead of bypassing its checks. This keeps one validator and one rules list. Remove that reason to restore the ordinary high refusal.
- `new-oq-2` — Should recovery trust the request or verify what ran? Check the saved model and effort against Orca's effective launch before recording, since settings can change while a start is pending. Remove this comparison to trust the request alone. Older pending launches used the account default.
- `new-oq-3` — How to recover a worker saved without its effort? Keep the launch intent until effort and its reason are durable, then let `home-record` finish only the same verified dispatch. This stays within Home’s scope. Replace this recovery step if the shared State writer gains support for saving effort with registration.

## Open items
Live dispatch remains untested. The owner’s trial timings and independent review outcomes belong in the pull request.

## For the reconcile
- Scoreboard — Home coordination, record the verified start policy and 30 isolated tests after merge.
- Open items resolved — KIT-687.
- Decided by the project manager — `new-oq-1`, `new-oq-2`, `new-oq-3`.
- New open items, variances and bugs — none.
