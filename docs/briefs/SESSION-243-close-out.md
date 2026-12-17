# SESSION-243 — Check other Codex callers — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-243-codex-callers-path-fallback.md](./BRIEF-session-243-codex-callers-path-fallback.md) · **Branch:** `session-243-kit667-codex-callers-path-fallback`
**Disposition:** **DONE**, not merged yet.
**PR:** #25 — "Session 243: Require a safe Orca runtime and matching Codex proof"
**Effort:** Not measured. No session totals available.

## What changed
- `skills/coordinate/2026-12-08-usage.py` centralizes path rejection and explains recovery. The legacy usage route checks the saved path and version.
- `skills/coordinate/2026-12-08-test-usage.sh` covers both copies, terminal only, neither, unsafe paths, links, restart refusal and stale proof.
- `docs/2026-12-08-codex-control.md` and the coordinate references `2026-12-12-coordinate-codex.md` and `2026-12-12-coordinate-tools.md` explain when to stop.

## Callers before this change
All files below are in `skills/coordinate/`. These outcomes come from source inspection. No live launch was attempted.

- `2026-12-08-usage.py` refused a coordinator restart in `codex_start`. Account usage readings used Orca directly. The legacy route could recommend a start from a stale true flag even with no runtime. Its `codex_app_server` helper takes the installer's explicit binary and does no discovery.
- `2026-12-08-codex-control.sh` failed the proof and cleared stale output without a binary. It also reads the home for workers.
- `2026-12-08-trial-merge.sh` refused sandbox checks before the trial.
- `2026-12-11-codex-handoff.sh` refused both terminal creation and final checks before commit or push.
- `2026-12-06-run-checks.sh` reads only the home from discovery. It executes the caller's explicit absolute executable with sandbox arguments. Trial merge and handoff stop before calling it. It does no automatic substitution.
- `2026-12-15-codex-reviewer.sh` blocked before checking plan login or running read-only review. This also blocks `2026-12-06-review-pr.sh` and `2026-12-12-review-canaries.py` through the same adapter.

## Business rules
- Legacy Codex routing: a saved proof must match the selected Orca executable path and release before a start or handover recommendation (`skills/coordinate/2026-12-08-usage.py`).

## Tests
The three fixture suites ran before and after with zero wrong. The changed files in the isolated test tree matched the committed files byte for byte. The policy suite used temporary homes and the installed rule checker. No Codex session started.

- `bash skills/coordinate/2026-12-08-test-usage.sh` — 612 → 622 passed. Both ended `All checks passed.`
- `bash skills/coordinate/2026-12-11-test-codex-handoff.sh` — 148 → 148 passed. Both ended `All checks passed.`
- `bash skills/coordinate/2026-12-07-test-review-pr.sh` — 430 → 430 passed. Both ended `All checks are right.`
- `bash hooks/2026-12-08-test-codex-execpolicy.sh` — baseline not run by design, final only 553 passed, 0 wrong. Ended `All checks passed.`
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` — 1 → 1 passed, plus 1 private repeat with `--words /dev/stdin`, 0 wrong. Each ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` — 1 successful scan, 234 existing matches. The final timing line was `time: 178.792ms`. The comparison against origin/main passed with zero new copies.

## Decisions
- `new-oq-1` — Should coordinate tools try PATH as setup does, allow only some launches or stop? Keep Orca as the sole automatic selection. Coordinator restart relies on Orca supplying the account and runs with full permissions. Control must probe the worker binary. Trial merge, handoff and their check runner rely on sandbox behavior or host isolation. Review relies on login status and read-only execution by the same trusted binary. Setup's plugin help probes and the updater's explicit binary establish none of these properties. Leave explicit installer and check-runner inputs unchanged. To reverse, add a separately verified account and sandbox path in the shared resolver and repeat the live proof for that release before allowing any launch.
- `new-oq-2` — Should usage trust the saved flag alone, run the binary on every read or check saved identity? Compare the path and exact recorded version with the numeric release folder. This rejects stale records without executing a program during discovery. To undo, revert the routing comparison and its fixtures together. Never treat the earlier flag as proof of a terminal copy.

## Open items
A replacement in the same folder with the same path cannot be detected by these metadata checks. Repeat the documented live proof on upgrades. No real accounts or sessions were tested.

## For the reconcile
**Scoreboard:** Coordinate runtime selection and legacy routing verified with fixtures.
**Open items resolved:** KIT-667.
**New open items:** None.
**Decided by the project manager:** `new-oq-1` and `new-oq-2`.
**Variances:** None.
**Bugs:** `new-bug-1` — The legacy route accepted proof for an absent or different runtime.
