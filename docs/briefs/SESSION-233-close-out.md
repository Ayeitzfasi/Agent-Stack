# SESSION-233 — Run the loop from Home chat — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-233-home-chat-loop.md](./BRIEF-session-233-home-chat-loop.md) · **Branch:** `session-233-kit671-home-chat-loop`
**Disposition:** DONE, not merged yet. Verified with isolated fixtures.
**PR:** #14 — "Session 233: Run the project loop from Home chat"
**Effort:** Not measured. No session totals available.

## What changed

- `docs/2026-12-06-agentic-loop.md` and `skills/coordinate/SKILL.md` distinguish Home from legacy terminal rounds.
- In `skills/coordinate/`, `2026-12-17-home-chat.md` and `2026-12-17-home-chat.py` cover handover, linked work, resumption and main-only merges. `2026-12-06-round-state.py` shares locks, queue checks and worker records.
- `2026-12-06-cleanup-check.sh` verifies the checkout and branch. `2026-12-12-stuck-workers.py` supports transcripts. The tools, coordinator session, rare cases and stuck worker references describe the Home path.
- `2026-12-06-test-coordinate.sh` includes `test-home-chat-loop.sh` and `2026-12-17-test-home-chat.py` in CI.

## Business rules

- Home ownership: The project's own bot can take over an agreed run and manage linked workers without another coordinator. Releases stay with the owner (`skills/coordinate/2026-12-17-home-chat.md`).

## Tests

- `bash skills/coordinate/test-home-chat-loop.sh` — 15 passed, 0 wrong. Last line `OK`. An early run exposed a shared started file between cases. Resetting that fixture isolated each case. Home tests include refused and repeated starts, takeover, stale locks, changed generation, mail resumption, parked checks, merge and cleanup.
- `bash skills/coordinate/2026-12-06-test-coordinate.sh` — 1,591 existing checks passed, 0 wrong before and after. Last line `All checks passed.` Its nested Home run passed the 11 cases then present. The expanded suite ran separately above.
- `bash skills/coordinate/2026-12-08-test-main-freeze.sh` — 138 passed, 0 wrong before and after. Last line `All checks passed.`
- `bash skills/coordinate/2026-12-12-test-mac-limits.sh` — 87 passed, 0 wrong before and after. Last line `All checks passed.`
- `bash skills/coordinate/2026-12-12-test-stuck-workers.sh` — 101 passed, 0 wrong before and after. Last line `All checks passed.`
- `bash skills/coordinate/2026-12-15-test-release-pr.sh` — 13 passed, 0 wrong on the base archive and the branch. Last line `13 passed, 0 wrong`.
- `bash skills/2026-12-12-test-skill-options.sh` — 102 passed, 0 failed before and after. Last line `skill options: 102 passed, 0 failed`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the same scan with a private `--words` list — 2 passed, 0 wrong. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` — exit 0. Local test logs also matched. Clean archives of base and implementation each reported 235 clones, 3.3% duplication. No new copies. Last line on the implementation archive `time: 446.278ms`.
- Five coordinate evaluations not run. Codex only and no paid evaluations. Command for an authorized run is `claude plugin eval . --case 'coordinate-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`.

## Decisions

- `new-oq-1` — Share the existing round or build another loop? Share it so terminal and Home follow the same limits and Ledger. Revert the Home entry path to restore terminal-only operation.
- `new-oq-2` — How can Home confirm a handover when a terminal handle is absent? Require an explicit transfer and match the Home, repository ID and generation instead of inferring vacancy. A live chat can have a null handle. To reverse, hold transfers until Orca supplies an equivalent ownership check.
- `new-oq-3` — Poll or end the turn? Use native worker reports and one item-linked CI wait with a deadline to avoid a second consumer. Remove the wait and use authorized manual wakes to reverse.

## Open items

KIT-672 covers remaining shared-manager guidance. No live run, worker start, CI wake or release was exercised. No hook changes or paid evaluations.

## For the reconcile

**Scoreboard:** One bot per project, Home loop portion only. Record as built and exercised with fixtures.
**Open items resolved:** KIT-671
**New open items:** None
**Decided by the project manager:** new-oq-1 through new-oq-3
**Variances:** None
**Bugs:** None
