# SESSION-235 — Codex safeguards — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-235-codex-hook-safeguards.md](./BRIEF-session-235-codex-hook-safeguards.md) · **Branch:** `session-235-kit674-codex-hook-safeguards`
**Disposition:** **PARTIAL**, not merged yet. Phase one only. All hooks intact.
**PR:** #11 — "Prove Codex safeguards with kit hooks intact"
**Effort:** Not measured. No session totals available.

## What changed
- Root and starter instructions, bots and adoption guidance carry the core rules. Setup preserves edited profiles.
- Restore now offers a project-scoped restart inventory. The two checks workflows test for new copies.
- The setup harness covers these three safeguards. Shared hook definitions and packaging are unchanged.

## Business rules
None.

## Tests

Local results for phase one. Each completed suite had zero failures. The last line shown for restore excludes shell notices about fixture process cleanup.

| Command | Passed | Last result |
|---|---:|---|
| `bash skills/setup-mac/test-codex-hook-safeguards.sh` | 12 | `OK` |
| `bash hooks/2026-12-12-test-core-rules.sh` | 43 | `core rules hook: 43 passed, 0 failed` |
| `bash hooks/2026-12-06-test-session-register.sh` | 40 | `All checks passed.` |
| `bash hooks/2026-12-12-test-dupcheck-stop.sh` | 21 | `21 passed, 0 failed` |
| `bash skills/restore-sessions/2026-12-06-test-restore.sh` | 99 | `All checks passed.` |
| `bash skills/setup-mac/2026-12-14-test-bots.sh` | 66 | `bots: 66 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-15-test-update-kit.sh` | 56 | `kit update: 56 passed, 0 failed` |
| `bash skills/adopt-repo/2026-12-12-test-repo-setup-check.sh` | 57 | `57 passed, 0 failed` |
| `bash templates/2026-12-06-test-template-release.sh` | 88 | `All checks passed.` |
| `bash templates/2026-12-12-test-template-checks.sh` | 82 | `All checks passed.` |
| `bash skills/2026-12-12-test-skill-options.sh` | 102 | `skill options: 102 passed, 0 failed` |

- The legacy-template regression failed against b115519. Adoption now holds both instruction files for review if either source cannot supply the current rules. The harness increased from 11 to 12 passes.
- Before edits the bot, release and other six baseline suites passed 65, 87 and their listed counts respectively. The first edited bot run failed both length assertions. Removing blank lines kept the 49-line limit.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a second pass with a private `--words` file outside Git passed 2/2. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed 1/1 on the implementation tree with 234 matches, ending with `time: 137.116ms`. The separate event comparison against origin/main exited 0 with no new clones. `git diff --check origin/main...HEAD` passed silently.
- Local shellcheck and actionlint were unavailable. Codex execution policy files were unchanged. No live restore, paid model, sign-in or browser test. This is kit tooling without an app UI.
- **not run** under the Codex-only dispatch, for each of `adopt-repo` and `restore-sessions` — `claude plugin eval . --case '<skill>-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`.

## Decisions

- `new-oq-1` — Keep a pointer or duplicate the full policy in AGENTS. Require the full CLAUDE section through identical pointers to keep one project copy. Maintain literal copies for independently loaded bot and worker instructions. Reverse by restoring the previous instruction files together.
- `new-oq-2` — A marker alone can survive user edits. Verify a digest or an exact known legacy body before refresh, leaving others for manual comparison. Revert the installer and its fixture changes together to undo.
- `new-oq-3` — Use a scoped inventory instead of automatic resume. The existing run records suffice for the fixture. Treat observations older than 90 seconds as uncertain to prevent stale liveness claims. Revert the restore helper and skill paragraph to withdraw it.
- `new-oq-4` — The coordinator extended scope to both starter instruction files, the starter checks job and its release test. The original local comparison missed a deliberate copy after main advanced. Use the PR base or pre-push SHA and keep standalone workflows self-contained. A revert PR can restore the prior workflows and tests. Both workflow changes need human review. No deploy step changed.

## Open items
- KIT-674 awaits GitHub evidence and coordinator verification before any packaging change. Fixture evidence covers local state and synthetic Orca responses. Real interrupted sessions and installed profiles were outside the test. Automatic register and Stop behavior still depend on hooks.

## For the reconcile
**Scoreboard:** Keep KIT-674 open pending phase two.
**Open items resolved:** None.
**New open items:** None.
**Decided by the project manager:** new-oq-1 through new-oq-4.
**Variances:** None.
**Bugs:** None.
