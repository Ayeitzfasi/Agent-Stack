# SESSION-237 — Protect Codex Stop trust during kit updates — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-237-stop-hook-trust.md](./BRIEF-session-237-stop-hook-trust.md) · **Branch:** `session-237-kit678-stop-hook-trust`
**Disposition:** **DONE**, not merged yet. The setup scope is complete. The Home failure remains unexplained.
**PR:** #18 — "fix(setup-mac): protect shared Codex installs and check Stop evidence"
**Effort:** Not measured. The worker has no reliable combined time and usage record.

## What changed
- `skills/setup-mac/2026-12-13-setup-mac.py` and `2026-12-15-update-kit.py` share a process check and distinguish version checks from offline Stop evidence.
- `skills/setup-mac/2026-12-13-test-setup-mac.sh` and `2026-12-15-test-update-kit.sh` cover busy and late starts, unchanged HEAD, changed bundles, incomplete evidence and rejection.
- `skills/setup-mac/SKILL.md`, `docs/2026-12-13-kit-upgrade-procedure.md` and `docs/testing/2026-12-17-stop-hook-trust.md` explain safe updates, recovery and the isolated evidence.

## Business rules
- Shared Codex kit installation: refuse while Codex is detected or process inspection fails (`skills/setup-mac/2026-12-13-setup-mac.py`).

## Tests
- `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` — 151 passed, 0 wrong. Last line `setup-mac: 151 passed, 0 failed`.
- `bash skills/setup-mac/2026-12-15-test-update-kit.sh` — 79 passed, 0 wrong. Last line `kit update: 79 passed, 0 failed`.
- `bash skills/setup-mac/2026-12-14-test-bots.sh` — 26 passed, 0 wrong. Last line `bots: 26 passed, 0 failed`.
- `npx jscpd@5.4.3 --no-tips --reporters ai .` — 1 run passed, 0 new copies. Last line `time: 265.925ms`. The reported setup matches are in unchanged lines.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the repeat with private identity metadata piped to `--words /dev/stdin` — 2 passed, 0 wrong. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `claude plugin eval . --case 'setup-mac-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` — not run for `plain-words-new-laptop` or `plain-words-update-kit`. The dispatch excludes extra model calls.
- The initial red run with the new installer cases against the previous code ended with `setup-mac: 145 passed, 5 failed`. Three unsafe refreshes reproduced. Two unrelated outside-checkout assertions failed because I put the suite's temporary directory inside the checkout. Restoring its normal disposable location resolved those two.

## Decisions
- `new-oq-1` — What proves recovery? The manager chose to preserve approvals and require positive Stop evidence on a completed turn over relying on startup or repeating review. Execution rechecks the bundle. Revisit if Codex provides an equivalent end-of-turn check.
- `new-oq-2` — How should setup prevent mid-session writes? Use the updater’s process check before direct installation and again under the shared locks. A warning alone allowed the fixture to change while busy. Replace the check through a revert and follow-up PR if Codex supplies an atomic idle check.
- `new-oq-3` — How should setup diagnose Stop? Compare supplied event metadata offline instead of starting an app server or inspecting histories. A live listing can create legacy trust state. Remove the optional check via revert PR if native diagnostics cover the comparison.

## Open items
- KIT-678 and KIT-674 need a matched successful Stop on a completed turn in the affected Home. No real account, installation or runtime turn tested. Process checks cannot block a subsequent launch.

## For the reconcile
**Scoreboard:** Setup safeguards and offline evidence check → Current at reconciliation. Live verification pending.
**Open items resolved:** None. Record the setup portion of KIT-678 only.
**New open items:** None.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`, `new-oq-3`.
**Variances:** None.
**Bugs:** `new-bug-1` — Direct install could refresh the shared cache during a session. Covered by the busy installer fixtures.
