# SESSION-252 — Start workers under Home with one tab — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-252-no-blank-agent-tab.md](./BRIEF-session-252-no-blank-agent-tab.md) · **Branch:** `session-252-kit702-no-blank-agent-tab`
**Disposition:** **DONE**, not merged yet. Reviews and CI follow on the pull request.
**PR:** #38 — "Session 252: Start workers under Home without an extra shell tab"
**Effort:** Not measured. No active-time or token report was available.

## What changed
- In `skills/coordinate/`, `SKILL.md` and `2026-12-17-home-chat.md` give both providers the parent and original shell steps.
- `2026-12-17-home-chat.py` resolves the verified folder and shares the shell check in `2026-12-08-usage.py` with Claude.
- `2026-12-11-profile.py` reads the placement preference. `2026-12-17-test-home-chat.py` tests it and both starts.

## Business rules
- Worker placement: New workspaces created from Home nest there by default. Choose `none` for top-level placement (`skills/coordinate/2026-12-11-profile.py`).
- Worker tabs: A new worker drops only its verified unused shell before launch (`skills/coordinate/2026-12-08-usage.py`).

## Tests
- `python3 -I skills/coordinate/2026-12-17-test-home-chat.py` ran 6 tests, 0 wrong. Last line `OK (skipped=1)`. The skipped class needs the coordinate fixture in CI. Before this change a direct run failed in setup with no fixture. The new tests exposed the missing cleanup on the old code.
- `bash skills/coordinate/2026-12-08-test-usage.sh` reported 622 passed, 0 wrong. Last line `All checks passed.` This run preceded the screen and background checks, which the focused tests cover.
- `bash skills/coordinate/2026-12-12-test-profile.sh` reported 74 passed, 0 wrong. Last line `profile setup repo: 74 passed, 0 failed`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` passed twice, 0 wrong, including a run with `--words <private-list>` outside Git. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed once with 231 existing copies, last line `time: 143.620ms`. The comparison with `--baseline-from-ref origin/main --fail-on-new-clones 0` passed, 0 new copies.
- Not run on this Mac by instruction — `bash hooks/2026-12-06-test-guard.sh` and `bash skills/coordinate/2026-12-06-test-coordinate.sh` run in CI. The owner excluded `claude plugin eval . --case 'coordinate-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`.

A disposable local workspace kept the requested branch and matched the origin/main commit. Orca returned the Home folder in both `workspaceLineage.parentWorkspaceKey` and `parent.selector`. The separate bot placement field still said top-level. The shell helper reduced the terminal count from one to zero. Removing the clean child by its exact identity deleted only its branch and left Home and the other workers in place. The final additional screen and background checks were tested with fixtures. The sidebar appearance and a full live worker start remain unverified.

## Decisions
- `new-oq-1` — How to remove the extra tab? Installed Orca help for worktree create, worker-start and terminal close shows no suppression flag. Agent-first starts cannot select the reserved branch through worker-start. Use the sole handle captured immediately after a setup-free creation, with a two-minute age limit, initial output within five seconds and the stock Mac prompt. This favors leaving an uncertain tab open over losing work. Omit `--fresh-shell` to disable cleanup.
- `new-oq-2` — How to identify Home? Use its verified chat's unique local folder from agent show instead of relying on the current directory, which can be the project. This preserves the explicit branch and base. The owner chose nesting by default and can set `loop.workspaceParent` to `none` to opt out.

## Open items
The security review identified a race between inspection and close. The final check now requires a background workspace, unchanged activity and output, one live terminal and no agent. Orca has no atomic conditional close, so simultaneous input after the final check remains possible. CI, the security recheck and the live checks above remain at close.

## For the reconcile
**Scoreboard:** Home coordination → Current at reconcile with focused tests and the local child trial.
**Open items resolved:** KIT-702
**New open items:** None
**Decided by the project manager:** `new-oq-1`, `new-oq-2`
**Variances:** None
**Bugs:** None
