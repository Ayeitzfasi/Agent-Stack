# SESSION-232 — Teach a project bot to learn in Home chat — Close-out

**Date:** 2026-12-17 · **Brief:** [`BRIEF-session-232-project-bot.md`](./BRIEF-session-232-project-bot.md) · **Branch:** `session-232-kit670-project-bot`
**Disposition:** **DONE**, not merged yet. Skill and offline checks only.
**PR:** #13 — "Session 232: Teach a project bot to learn its project in Home chat"
**Effort:** Not measured. No session time or token totals available.

## What changed
- `docs/2026-12-06-decisions.md` records decision 121 replacing 116 and marks the legacy handover boundary.
- `skills/project-bot/SKILL.md` guides Home setup, read-only learning, private notes and upkeep.
- `skills/project-bot/2026-12-17-verification.md` covers owner turns and evidence changes on paper.
- `skills/project-bot/test-project-bot.sh` checks the instructions and runs the existing route verifier. `skills/project-bot/2026-12-17-test-project-bot.sh` exposes the same test to CI.

## Business rules
- One project manager: One owner-accepted bot, direct Home request and verified project route before management (`skills/project-bot/SKILL.md`).
- Private learning: Review the sourced page before saving. Only explicit approval of current changes permits private additions (`skills/project-bot/SKILL.md`).
- Upkeep: Check after merges and on an approved daily schedule. Offer connections only on demand (`skills/project-bot/SKILL.md`).

## Tests
- `test -s skills/project-bot/SKILL.md` passed 1/1, silent exit 0. The new test failed as expected before the skill existed.
- `bash skills/project-bot/test-project-bot.sh` passed 29/29. Last line `project bot: 29 passed, 0 failed`.
- `bash skills/2026-12-12-test-skill-options.sh` passed 102/102 before and 106/106 after. Last lines `skill options: 102 passed, 0 failed` and `skill options: 106 passed, 0 failed`.
- `bash skills/coordinate/2026-12-06-test-coordinate.sh` passed before (count not captured) and 1,591/1,591 after. Both ended with `All checks passed.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed twice offline from cache. 235 matches, 3.3%, none involving the change. Last lines `time: 141.800ms` and `time: 135.770ms`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the repeat with private `--words` from local identity metadata passed 2/2. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`

Not run by design — live bot actions, real sign-ins, scheduling and paid model evaluations. The paper cases describe expected turns. Only the instructions and temporary checkout routes were tested locally.

## Decisions
- `new-oq-1` — What if no run exists? Allow a draft or let the bot claim the repo. Choose a draft only. The existing route check prevents two managers and KIT-671 owns binding. Replace the hold with verified Home registration when that lands.
- `new-oq-2` — How should daily upkeep work? Choose approved read-only refreshes with separate approval for each save over automatic note changes. This keeps stale or injected material out. Revise the approval step only if the owner changes that policy.
- `new-oq-3` — How to verify without a real bot? Use the existing route helper in temporary checkouts and written scenarios instead of a new bot simulator. This tests the real ownership checks without client access. Replace the paper exercise with an owner-led trial when authorised.

## Open items
KIT-671 handles Home run ownership and the real work loop. KIT-672 covers setup and older guidance. KIT-673 handles schedule configuration. Verify the owner journey during an approved trial.

## For the reconcile
**Scoreboard:** Mark the KIT-670 skill and fixture checks Current at reconciliation. The kit has 25 skills. Keep the remaining Home work Planned and the real bot trial unverified.
**Open items resolved:** KIT-670.
**New open items:** None.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`, `new-oq-3`. Decision 121 records the owner’s choice.
**Variances:** None.
**Bugs:** None.
