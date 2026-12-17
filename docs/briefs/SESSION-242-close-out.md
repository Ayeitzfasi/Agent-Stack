# SESSION-242 — Codex Git marketplace receipts — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-242-codex-cache-metadata.md](./BRIEF-session-242-codex-cache-metadata.md) · **Branch:** `session-242-kit683-codex-cache-metadata`
**Disposition:** **DONE**, not merged yet.
**PR:** #22 — "fix(setup-mac): validate Codex Git marketplace receipts before comparing packages"
**Effort:** Not measured. Session totals unavailable.

## What changed
- Setup and update share receipt verification against the checked configuration and each Git tree. The preview adds no network calls.
- The shared fixture and both CLI suites cover fresh installation, old and current revisions, malformed metadata, content and mode drift, and rollback.
- The Codex package test guide records the tagged upstream activation and copy behaviour.

## Business rules
None.

## Tests
All runs had zero failures. The Git suites use temporary repositories and simulated Codex commands. The runtime test reads a synthetic local installation with confined Codex 0.178.0. Turn evidence is synthetic.

- `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` passed 153. Last line `setup-mac: 153 passed, 0 failed`
- `bash skills/setup-mac/2026-12-15-test-update-kit.sh` passed 130. Last line `kit update: 130 passed, 0 failed`
- `bash tests/codex-package/test-package.sh --require-runtime` passed 18. Last line `18 passed, 0 wrong`
- `bash tests/codex-turn/test-turn.sh` passed 130. Last line `130 passed, 0 wrong`
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and repeat with a private temporary `--words` list passed 2. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed 1. Last line `time: 191.023ms`
- `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters ai .` passed 1. Last line `time: 744.411ms`
- `git diff --check origin/main...HEAD` passed 1, silent.

Both copy scans reported 234 existing matches. Zero new copies.

## Decisions
- `new-oq-1` — Use installed data or synthetic stores? Use synthetic Git stores and confined local discovery to isolate the check. Revise the fixture against the tagged implementation when the runtime changes.
- `new-oq-2` — Reject every extra file, ignore the name or verify each copy? Check the exact five fields, configured URL and ref, empty sparse paths and full Git HEAD before excluding only a bounded untracked root receipt. This keeps the package comparison stable across different receipt presence while retaining Git integrity checks. Revert the exception by pull request to return to strict rejection.

## Open items
Live installation, actual Codex Git fetch and upgrade, active account inventory, concurrent access and actual rollback were not run. The smallest post-merge check is one owner-authorized `python3 -I skills/setup-mac/2026-12-15-update-kit.py --check` from a reviewed checkout. A healthy older kit should show a version change without a repair. A matching one should be current. Stop at the preview.

## For the reconcile
**Scoreboard:** Setup and update can recognize verified Codex Git receipts. Limit evidence to offline Git tests and confined local discovery.
**Open items resolved:** KIT-683.
**New open items:** None.
**Decided by the project manager:** new-oq-1 and new-oq-2.
**Variances:** None.
**Bugs:** False repair and rollback on matching generated Git metadata covered by KIT-683.
