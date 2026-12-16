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
- Fix round 1 changed `docs/2026-12-06-agentic-loop.md`, the Home guidance and helper, round-state and Home tests. The same session records both findings here.

## Business rules

- Home ownership: The project's own bot can take over an agreed run and manage linked workers without another coordinator. Releases stay with the owner (`skills/coordinate/2026-12-17-home-chat.md`).
- Home refresh: Only an owner-authorized, checkpointed native handover to the same bot's owner Home can replace the registered chat ID (`skills/coordinate/2026-12-17-home-chat.md`).

## Fix round 1

Fixed coordinator#1: Added an owner-authorized checkpoint and explicit completion under the existing State locks. A successor must prove a native handover, previous Home closure, the same local bot and project, a quiet run and exactly one generation advance. Ordinary wakes cannot replace the route.

Fixed coordinator#2: Accepted `in_progress`, checked item and worker scope and held incomplete inventories. Verified a finished repair stays blocked in `fixing` until the coordinator moves it to `waiting-checks` for the usual checks.

Orca 1.4.310 evidence came from local CLI help, the bot item status and worker list formatters, and the installed Home replacement and run response handlers. Only synthetic fixtures exercised transfers. The owner must give the instruction directly in the owner Home. The approval flag records that instruction and cannot authenticate a prompt's author. A run with no outstanding Orca work can become unbound on replacement. State never calls `run-use` to recover it. Keep the same Home for idle runs and use `/clear` for fresh context if available. Recheck hook approval separately.

### Fix round checks

- `bash skills/coordinate/test-home-chat-loop.sh` — 24 passed, 0 wrong. Last line `OK`.
- `bash skills/coordinate/2026-12-06-test-coordinate.sh` — 1,591 checks passed, 0 wrong, plus 24 nested Home tests. Last line `All checks passed.`
- `bash skills/2026-12-12-test-skill-options.sh` — 102 passed, 0 failed. Last line `skill options: 102 passed, 0 failed`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and with private `--words /dev/stdin` — 2 passed, 0 wrong. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` — 1 scan passed, 235 clones, 3.2% duplication. No increase in clone count. Last line `time: 153.782ms`.

## Tests

Original session evidence before fix round 1 follows.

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
- `new-oq-4` — Can a replacement take an unbound run? Require native ownership and a matching replacement receipt. The CLI omits coordinator chat identity from run-show and offers no conditional run-use, so an attempted bind could displace a competitor. Keep the existing Home to avoid this risk. Remove the refresh command to return to a fixed Home ID.
- `new-oq-5` — Page through results or hold? Require one complete page for a consistent start count and item check. Hold on continuation or an incomplete reply. Replace this limit with verified snapshot pagination if larger runs need it.

## Open items

KIT-672 covers remaining shared-manager guidance. No live run, worker start, CI wake or release was exercised. No hook changes or paid evaluations.

## For the reconcile

**Scoreboard:** One bot per project, Home loop portion only. Record as built and exercised with fixtures.
**Open items resolved:** KIT-671
**New open items:** None
**Decided by the project manager:** new-oq-1 through new-oq-5
**Variances:** None
**Bugs:** None
