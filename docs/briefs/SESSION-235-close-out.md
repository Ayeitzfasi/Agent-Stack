# SESSION-235 — Codex safeguards — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-235-codex-hook-safeguards.md](./BRIEF-session-235-codex-hook-safeguards.md) · **Branch:** `session-235-kit674-codex-hook-safeguards`
**Disposition:** **PARTIAL**, not merged yet. Prerequisites only. GitHub proof belongs on PR #11. All hooks intact.
**PR:** #11 — "Prove Codex safeguards with kit hooks intact"
**Effort:** Not measured. No session totals available.

## What changed
- Root and starter instructions, bots and adoption guidance carry the core rules. The upstream compatibility installer leaves profiles alone.
- Recovery verifies the current Home through coordinate, inventories linked work across pages and holds uncertain launches. The two checks workflows test for new copies.
- The setup harness covers these three safeguards. Shared hook definitions and packaging are unchanged.

## Business rules
None.

## Tests

Resumed session, final local runs with zero failures. The last line shown for restore excludes shell notices about fixture process cleanup.

| Command | Passed | Last result |
|---|---:|---|
| `bash skills/setup-mac/test-codex-hook-safeguards.sh` | 24 | `OK` |
| `bash skills/coordinate/test-home-chat-loop.sh` | 24 | `OK` |
| `bash skills/project-bot/2026-12-17-test-project-bot.sh` | 30 | `project bot: 30 passed, 0 failed` |
| `bash skills/project-bot-setup/2026-12-17-test-project-bot-setup.sh` | 109 | `project-bot-setup: 109 passed, 0 failed` |
| `bash hooks/2026-12-12-test-core-rules.sh` | 43 | `core rules hook: 43 passed, 0 failed` |
| `bash hooks/2026-12-06-test-session-register.sh` | 40 | `All checks passed.` |
| `bash hooks/2026-12-12-test-dupcheck-stop.sh` | 21 | `21 passed, 0 failed` |
| `bash skills/restore-sessions/2026-12-06-test-restore.sh` | 99 | `All checks passed.` |
| `bash skills/setup-mac/2026-12-14-test-bots.sh` | 26 | `bots: 26 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-15-test-update-kit.sh` | 79 | `kit update: 79 passed, 0 failed` |
| `bash skills/adopt-repo/2026-12-12-test-repo-setup-check.sh` | 57 | `57 passed, 0 failed` |
| `bash templates/2026-12-06-test-template-release.sh` | 88 | `All checks passed.` |
| `bash templates/2026-12-12-test-template-checks.sh` | 82 | `All checks passed.` |
| `bash skills/2026-12-12-test-skill-options.sh` | 110 | `skill options: 110 passed, 0 failed` |

- With the real Home bind fixture, the old helper refused a valid chat because it forwarded a handle. The current route passed. The workspace guard also caught an unsafe fixture root, now a dedicated subfolder. The first merged bot run failed the orchestrator length assertion. Removing two blank lines kept all upstream instructions.
- The identical scan scripts extracted from both YAML files accepted clean TypeScript and rejected a copy on pull requests and pushes, including after origin/main advanced. A full starter copy also passed the clean PR case and rejected the duplicate push. No independent generated repository or deploy job was run.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a second pass with a private `--words` file outside Git passed 2/2. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed 1/1 on the implementation tree with 234 matches, ending with `time: 197.047ms`. `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters ai .` passed 1/1 with no new clones, ending with `time: 597.540ms`. `git diff --check origin/main...HEAD` passed silently.
- Codex execution policy files were unchanged. No live restore, paid model, sign-in or browser test. This is kit tooling without an app UI.
- **not run** because paid calls are excluded, for each of `adopt-repo` and `restore-sessions` — `claude plugin eval . --case '<skill>-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`.

## Decisions

- `new-oq-1` — Keep a pointer or duplicate the full policy in AGENTS. Require the full CLAUDE section through identical pointers to keep one project copy. Maintain literal copies for independently loaded bot and worker instructions. Reverse by restoring the previous instruction files together.
- `new-oq-2` — The first approach compared body digests before refreshing marked profiles. Current main retired bot refresh. Keep its no-write installer and tests to protect local edits and runtime checks. Reintroducing refresh would require a separately approved change.
- `new-oq-3` — Use a scoped inventory instead of automatic resume. The existing run records suffice for the fixture. Treat observations older than 90 seconds as uncertain to prevent stale liveness claims. Revert the restore helper and skill paragraph to withdraw it.
- `new-oq-4` — The coordinator extended scope to both starter instruction files, the starter checks job and its release test. The original local comparison missed a deliberate copy after main advanced. Use the PR base or pre-push SHA and keep standalone workflows self-contained. A revert PR can restore the prior workflows and tests. Both workflow changes need human review. No deploy step changed.
- `new-oq-5` — Reuse Home verification or reconstruct authority from supplied handles. Use the existing verifier on both sides of the read, checking the immutable project, self chat, bot, run and generation. This rejects stale transfers. Withdraw the inventory command to undo, leaving coordinate unchanged.
- `new-oq-6` — Follow validated cursors or refuse all multipage inventories. Follow item and worker pages to retain deferred attempts. Hold partial results, missing identities and pending starts. Revert to refusing any cursor if the API changes. Never replay a launch.

## Open items
- KIT-674 awaits GitHub evidence and coordinator verification before any packaging change. Fixture evidence covers local state and synthetic Orca responses. Real interrupted sessions and installed profiles were outside the test. Without hooks there is no automatic startup injection, register-based interruption and usage attribution or Stop warning. Written instructions require active loading. Existing profiles and adopted projects require separate verification. Approval gives no evidence of Stop execution.

## For the reconcile
**Scoreboard:** Keep KIT-674 open pending phase two.
**Open items resolved:** None.
**New open items:** None.
**Decided by the project manager:** new-oq-1 through new-oq-6.
**Variances:** None.
**Bugs:** None.
