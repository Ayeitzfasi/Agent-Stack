# SESSION-238 — Isolate Codex Stop trust failures — Close-out

**Date:** 2026-12-17 · **Brief:** [`BRIEF-session-238-stop-runtime-proof.md`](./BRIEF-session-238-stop-runtime-proof.md) · **Branch:** `session-238-kit679-stop-runtime-proof`
**Disposition:** **DONE**, not merged yet. Offline investigation complete. The Home failure remains unattributed.
**PR:** #17 — "test(coordinate): isolate Stop trust failures and verify the kit handler"
**Effort:** Not measured because the worker has no active-time or token meter.

## What changed
- [Stop test](../../skills/coordinate/2026-12-17-test-stop-trust.sh) separates a fingerprint comparison from a real handler invocation.
- [Research report](../testing/2026-12-17-stop-runtime.md) records the tagged execution path, limits, recovery options, next measurement and unsent issue draft.
- [Probe handoff](../../handoffs/2026-12-17-session-238-kit679-stop-runtime-proof.md) records why the optional isolated inventory attempt stopped.

## Business rules
None

## Tests
- `bash skills/coordinate/2026-12-17-test-stop-trust.sh` passed 13, wrong 0. Last line `13 passed, 0 wrong (fixture and kit handler, no Codex event)`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the same scan with a private list through `--words /dev/stdin` passed 2, wrong 0. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` from cache on archived origin/main and this branch passed 2, wrong 0. Both found 235 clones (3.2%), none added. Last lines `time: 159.399ms` and `time: 135.088ms`.
- Confined Codex inventory probe failed twice before a reply. A real host Stop was **not run**. No standalone Stop request exists in the tagged protocol. Only a separately authorized host completion could supply that evidence.

## Decisions
- new-oq-1. What proves handler success? Use an invocation marker and exit/output checks over silence alone because the handler can skip silently. Replace the marker with an equivalent positive witness if the handler changes.
- new-oq-2. How to test without an event request? Use the authorized offline fixture over further app-server probes. Listing cannot trigger Stop and two confined probes returned no reply. Replace the comparison model with a supported isolated host test when available, retaining the command checks.

## Open items
- KIT-674 remains open for review after changes. See new-1 for execution evidence.

## For the reconcile
**Scoreboard:** Record session 238 as Research for host attribution and tested offline for the handler.
**Open items resolved:** KIT-679 investigation only.
**New open items:** new-1 — Identify the failing Stop source and verify recovery, high priority. Trigger on authorized access to same-server completion and comparison evidence.
**Decided by the project manager:** new-oq-1 and new-oq-2.
**Variances:** None.
**Bugs:** None newly attributed.
