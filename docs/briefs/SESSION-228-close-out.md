# SESSION-228 — Install rehearsal and second Mac checklist — Close-out

**Date:** 2026-12-16 · **Brief:** [BRIEF-session-228-second-mac-checklist.md](./BRIEF-session-228-second-mac-checklist.md) · **Branch:** `session-228-kit504-second-mac-checklist`
**Disposition:** **DONE**, not merged yet. KIT-504 rehearsal and checklist complete. The second Mac still needs a live run.
**PR:** #5 — "Session 228: Rehearse the GitHub install and guide the second Mac setup"
**Effort:** Not measured. Session totals unavailable.

## What changed
- [Checklist](../guide/2026-12-16-second-mac-checklist.md) gives the owner the order, checks and recovery steps through a practice merge.
- [Rehearsal](../testing/2026-12-16-clean-install-rehearsal.md) separates observed results from the coordinator's hook prompt. Merged the session 227 baseline from main to match the GitHub revision tested.

## Business rules
None.

## Tests
No kit test script covers these documents. No before and after pass counts apply.

- Four checks passed silently, zero wrong. Ran `test -s docs/guide/2026-12-16-second-mac-checklist.md`, `test -s docs/testing/2026-12-16-clean-install-rehearsal.md`, `grep -qi 'not run' docs/testing/2026-12-16-clean-install-rehearsal.md` and `git diff --quiet origin/main -- skills templates hooks bots README.md`. The last initially detected the older branch base and passed after syncing.
- Local file and syntax check passed. Last line `29 local file links resolved, 3 shell blocks parsed, 20 steps in order`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and again with `--words` and a private list both passed. Last line for each `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` exited 0. 235 existing clones (3.3%), none in the changed documents. Last line `time: 110.271ms`.
- Both GitHub installs worked. Both starter dry runs returned 1 for outstanding work. 25 done including 14 skips, 2 to do, 4 for the owner, 0 blocked. Text ended with `Stop 2, macOS prompts and settings: hooks`.
- `setup-mac update --check` exited 1. Last line `Orca is unavailable. No bot instructions changed.` Owner sign-ins, sessions, hook approvals, `--apply` and live project work were **not run** because they require owner access or actions outside the trial. See the rehearsal for exact commands and checksum timing.

## Decisions
- `new-oq-1` — Should one verdict cover the whole move? Separate measured results, coordinator observations and vendor instructions so the owner can see the gaps. Replace assumptions with dated results on the second Mac.
- `new-oq-2` — Should the preview query live Orca? Excluded it to keep real bots outside the trial. Repeat with Orca open during the move.
- `new-oq-3` — Follow main or owner releases? Recommend prod once released to limit repeated hook reviews. No setting changed. The owner can keep main or review a return to it with the coordinator.

## Open items
- Verify the live update preview, trust prompts, connections, bots and practice merge on the second Mac. A later Claude CLI state comparison differed after the immediate comparison matched. The cause is unknown.

## For the reconcile
**Scoreboard:** Exercised — add the isolated install on the first Mac. Leave Shipped unchanged.
**Open items resolved:** None. Keep KIT-504, KIT-505, KIT-559 and KIT-136 open for the move and installed kit checks.
**New open items:** None.
**Decided by the project manager:** `new-oq-1`, `new-oq-2`, `new-oq-3`.
**Variances:** None.
**Bugs:** None fixed.
