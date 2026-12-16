# SESSION-241 — Offline completed-turn evidence — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-241-codex-turn-check.md](./BRIEF-session-241-codex-turn-check.md) · **Branch:** `session-241-kit682-codex-turn-check`
**Disposition:** **DONE**, not merged yet. Offline checker only.
**PR:** #20 — "test(codex): verify completed turns for the hook-free kit variant"
**Effort:** Not measured. Session totals unavailable.

## What changed
- `tests/codex-turn/` contains a bounded stdin checker, a synthetic fixture suite and the shell entry point. Legacy verification stays unchanged.
- `docs/testing/2026-12-17-codex-turn.md` documents the projection, the owning client's role and what cannot be verified.

## Business rules
None.

## Tests
All local runs below had zero failures. The package test used confined Codex 0.178.0 inventory with a synthetic store. Turn and policy evidence was synthetic.

| Command | Passed | Last line |
|---|---:|---|
| `bash tests/codex-turn/test-turn.sh` | 130 | `130 passed, 0 wrong` |
| `bash tests/codex-package/test-package.sh --require-runtime` | 17 | `17 passed, 0 wrong` |
| `bash skills/setup-mac/test-codex-hook-safeguards.sh` | 24 | `OK` |
| `bash skills/setup-mac/2026-12-15-test-update-kit.sh` | 79 | `kit update: 79 passed, 0 failed` |
| `bash skills/coordinate/2026-12-17-test-stop-trust.sh` | 13 | `13 passed, 0 wrong (fixture and kit handler, no Codex event)` |
| `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and repeat with private temporary `--words` | 2 | `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.` |
| `npx jscpd@5.4.3 --no-tips --reporters ai .` | 1 | `time: 147.035ms` |
| `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters ai .` | 1 | `time: 736.065ms` |
| `git diff --check origin/main...HEAD` | 1 | Silent |

Both copy scans found 234 existing matches, zero added. Inspected the generated protocol schema inside the package sandbox. Live validation with `python3 -I -B tests/codex-turn/2026-12-17-check-turn.py` on host-supplied input was **not run**. No account, session, approval, install or policy access.

## Decisions
- `new-oq-1` — Extend the legacy verifier or provide a separate offline command? Keep separate commands because their required kit hook counts conflict. Reuse the setup identity and existing sanitized input guards. Withdraw the new directory and guide by revert PR to undo.
- `new-oq-2` — Infer completeness from a completed turn or require independent host observations? Require a complete, single-turn stream, matching context, explicit diagnostics, reference inventory and expected multiplicities. Notifications alone cannot prove ownership or rule out lost events. Replace the wrapper if an authenticated host export provides these facts.
- `new-oq-3` — Guess ownership for ambiguous handlers or limit supported evidence? Accept uniquely matched synchronous non-plugin command hooks with clean results. Missing plugin identity on runs makes wider attribution uncertain. Extend the profile with protocol evidence and tests before supporting other shapes.

## Open items
No verified complete export for an existing Home. Actual turns, cold resume, skill execution and installed safeguards remain unverified. CI does not discover this test directory.

## For the reconcile
**Scoreboard:** KIT-682 covers the offline checker and synthetic tests only. Keep live validation separate.
**Open items resolved:** KIT-682 (offline scope).
**New open items:** None.
**Decided by the project manager:** new-oq-1 through new-oq-3.
**Variances:** None.
**Bugs:** None.
