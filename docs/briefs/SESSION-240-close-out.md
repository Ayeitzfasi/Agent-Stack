# SESSION-240 — Codex skills package — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-240-codex-skill-package.md](./BRIEF-session-240-codex-skill-package.md) · **Branch:** `session-240-kit681-codex-skill-package`
**Disposition:** **DONE**, not merged yet. Offline scope only.
**PR:** #21 — "fix(codex): verify skills-only installs and repair stale kit caches"
**Effort:** Not measured. No session totals available.

## What changed
- The Codex manifest points at the shared skills with an explicit empty inline map. Confined discovery reads the full committed tree and distinguishes the legacy and injected four-handler controls.
- `setup-mac codex-kit` and `setup-mac update` share source, integrity, inventory and rollback checks. The preview identifies same-revision repairs. Legacy Stop evidence remains available.
- The guide, checklist, upgrade procedure and affected skills explain the two variants.

## Business rules
None.

## Tests

Local checks on the implementation, zero failures in the final runs. The register and restore counts exclude fixture cleanup notices.

| Command | Passed | Last result |
|---|---:|---|
| `bash skills/setup-mac/test-codex-hook-safeguards.sh` | 24 before and 24 after | `OK` |
| `bash tests/codex-package/test-package.sh --require-runtime` | 17 before, 18 after | `17 passed, 0 wrong`, then `18 passed, 0 wrong` |
| `bash tests/codex-package/test-package.sh --simulate` | 17 | `17 passed, 0 wrong` |
| `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` | 153 | `setup-mac: 153 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-15-test-update-kit.sh` | 98 | `kit update: 98 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-14-test-bots.sh` | 26 | `bots: 26 passed, 0 failed` |
| `bash skills/zeroe-start/2026-12-12-test-mac-check.sh` | 27 | `mac check: 27 passed, 0 failed` |
| `bash skills/2026-12-12-test-skill-options.sh` | 110 | `skill options: 110 passed, 0 failed` |
| `bash hooks/2026-12-12-test-core-rules.sh` | 43 | `core rules hook: 43 passed, 0 failed` |
| `bash hooks/2026-12-06-test-session-register.sh` | 40 | `All checks passed.` |
| `bash hooks/2026-12-12-test-dupcheck-stop.sh` | 21 | `21 passed, 0 failed` |
| `bash skills/coordinate/2026-12-17-test-stop-trust.sh` | 13 | `13 passed, 0 wrong (fixture and kit handler, no Codex event)` |
| `bash skills/restore-sessions/2026-12-06-test-restore.sh` | 99 | `All checks passed.` |

- Local Python Markdown check after correcting the owner checklist link, 116/116, `116 local links and anchors passed in 8 documents`. Git comparison against the assigned base for Claude manifests, hooks, workflows and shared records and `git diff --check origin/main...HEAD` passed silently, 2/2.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a private `--words` pass outside Git, 2/2, `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed 1/1 with 234 existing matches, `time: 185.417ms`. `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters ai .` passed 1/1 with no new copies, `time: 1.57s`.
- Paid or online evaluations **not run** for `setup-mac` and `house-conventions` under the offline-only scope. Command for each is `claude plugin eval . --case '<skill>-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`.

## Decisions

- `new-oq-1` — How to test what ships? Export all of HEAD instead of manufacturing a manifest or filtering resources. Removing the manifest in a disposable control preserves legacy behavior and catches a missing shipping file. Revert the builder and manifest together to restore the research fixture.
- `new-oq-2` — How to refresh an unchanged revision? Replace the backed-up kit store instead of overlaying the cache. Git tree checks catch changed bytes and modes at the same commit. Local comparison retains uncommitted changes. Revert both installer and updater together to withdraw this repair route.
- `new-oq-3` — How to recognize unrelated hooks? Compare ordered records including trust and commands, excluding the absolute display number that removal can shift. Counting alone misses changed definitions. Restore strict numbering if the runtime guarantees stable numbers.

## Open items
Discovery used confined Codex 0.178.0 with synthetic homes, simulated cache writes and a separate user hook. No live install, signed-in account, real managed policy, Claude execution, real marketplace fetch, model session or completed turn was tested. Listing can initialize a legacy baseline during an approved install. Preview does not run Codex. Keep starts paused during any separately approved validation. Check each account, a fresh chat and a cold Home resume before relying on the result.

Skills-only Codex loses automatic startup injection, register-based interruption detection and usage attribution, and the end-of-turn duplicate warning. Verify written instructions and run recovery separately. Require the local duplicate check and CI on the submitted head. Older readers can still load the four defaults.

## For the reconcile
**Scoreboard:** Record KIT-681 package and transaction proof after merge. Keep activation unverified.
**Open items resolved:** KIT-681 implementation only.
**New open items:** None.
**Decided by the project manager:** new-oq-1 through new-oq-3.
**Variances:** None.
**Bugs:** None.
