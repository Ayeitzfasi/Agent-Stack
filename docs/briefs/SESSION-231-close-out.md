# SESSION-231 — One-message Mac setup — Close-out

**Date:** 2026-12-16 · **Brief:** [BRIEF-session-231-one-message-setup.md](./BRIEF-session-231-one-message-setup.md) · **Branch:** `session-231-kit666-one-message-setup`
**Disposition:** **DONE**, not merged yet. KIT-666 passed local fixture checks.
**PR:** #9 — "Session 231: Start Mac setup with one message to Claude Code or Codex"
**Effort:** Not measured. No session time or token totals available.

## What changed
- `README.md`, `skills/setup-mac/SKILL.md` and `docs/guide/2026-12-16-second-mac-checklist.md` start from the same request and cover owner approvals, Codex closure, restart and verification.
- `skills/setup-mac/2026-12-13-setup-mac.py` and its test cover terminal Codex, exact jscpd, dated owner decisions and a private Git author warning.
- `hooks/2026-12-06-hook-check.sh` and its test separate local hooks and group reviews with a digest of the underlying list.
- `skills/setup-mac/2026-12-15-update-kit.py` and its test keep the version preview available when Orca is closed.

## Fix round 1

- Fixed F1: Read each settings file once by device and inode. User settings take priority when the project is the home folder or links to the same file. Distinct project files remain visible.
- Fixed F2: Name only the exact home-relative `.orca/agent-hooks/claude-hook.sh` script Orca. Show named scripts in place of shell keywords and keep additional scripts and inline targets visible.
- Fixed F3: Keep shell hooks in NETWORK review. Explain when only literal loopback hosts were found, including variable ports, and ask for confirmation. Other or unreadable hosts keep the uncertainty warning.

## Business rules
- Owner preferences: Only Find My Mac, automatic update timing and login items can be declined. The dated choice persists until reset and counts toward readiness (`skills/setup-mac/2026-12-13-setup-mac.py`).
- Hook approval: The owner reviews each active plugin or app with external or uncertain destinations. A changed review list requires fresh approval (`hooks/2026-12-06-hook-check.sh`).

## Tests
The five suite totals went from 412 to 493 passing checks. Round 1 reran the two affected suites. The other three results come from the first pass. Last lines before → after

- `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` — `setup-mac: 112 passed, 0 failed` → `setup-mac: 147 passed, 0 failed`
- `bash skills/setup-mac/2026-12-15-test-update-kit.sh` — `kit update: 52 passed, 0 failed` → `kit update: 56 passed, 0 failed`
- `bash hooks/2026-12-06-test-hook-check.sh` — `All 81 checks are right.` → `All 123 checks are right.`
- `bash skills/2026-12-12-test-skill-options.sh` — `skill options: 102 passed, 0 failed` → `skill options: 102 passed, 0 failed`
- `bash skills/setup-mac/2026-12-14-test-bots.sh` — `bots: 65 passed, 0 failed` → `bots: 65 passed, 0 failed`
- Round 1 began at `d0d0848` with `All 103 checks are right.` and `setup-mac: 147 passed, 0 failed`. Running the expanded hook suite on that code ended with `21 of 123 checks are wrong.` The revised hook and setup suites passed 270/270. Only temporary scripts and settings were used.
- CI on `42e7023` reported `1 of 123 checks are wrong.` Python warned on stderr about a positional `maxsplit`. The hook now passes it by name and retains the empty-stderr assertion.
- New regressions against the old implementation failed for missing Codex support, prefixed jscpd output, declined preferences, hook grouping and changed paths, the public author warning and offline preview. With current kits, the old preview exited 1 at the bot listing.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the same scan with a private `--words` file outside Git passed 2/2. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` ran offline from cache. Both scans exited 0 with 235 matches, 3.3%, no new copies. Last lines `time: 171.640ms` → `time: 262.813ms`.
- `git diff --check origin/main...HEAD` passed silently. Local guide link check ended with `43 local links verified`.
- **not run** — `claude plugin eval . --case 'setup-mac-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`. The owner decided on 16 Dec 2026 to skip skill evaluations.
- **not run** — live `setup-mac` and `setup-mac update --check`. The dispatch requires stubs, no installs and no real settings changes.

## Decisions
- `new-oq-1` — Which preferences can be declined? Allow the three above instead of Find My alone because each is an owner-managed Mac preference. Keep sign-ins and required protections mandatory. Use `--reset <id>` to reconsider, or narrow the allow-list by pull request.
- `new-oq-2` — How to judge another Codex? Probe the five plugin subcommands and required options in the selected account before writes. A version floor cannot tell which features a bundled build exposes. Installing Orca's own runtime restores its priority.
- `new-oq-3` — How to group approvals? Hash the complete evidence for each review because comparing visible hosts alone misses changed paths and arguments. Keep uncertain commands flagged. A revert can restore individual rows and invalidate the grouped approvals.
- `new-oq-4` — Which Git address matters? Read the effective author instead of just local configuration to include inherited settings and overrides. A follow-up can change the warning without touching Git configuration.
- `new-oq-5` — How to spot repeated files? Use file identity instead of comparing path strings so aliases count once and independent files with the same contents still count separately. Revert the identity check to return to path-based processing.

## Open items
- Other callers still require Orca's own Codex binary. In `skills/coordinate/` these are `2026-12-08-usage.py` (`codex_start`), `2026-12-08-codex-control.sh`, `2026-12-08-trial-merge.sh`, `2026-12-11-codex-handoff.sh` and `2026-12-15-codex-reviewer.sh`. The run-checks helper reads the home only. The updater already has a PATH fallback. See also `2026-12-12-coordinate-tools.md`, `2026-12-12-coordinate-codex.md` and `docs/2026-12-08-codex-control.md`.
- Reconcile the old Mac status and preview wording in `KIT_OPEN_ITEMS.md` and `docs/KIT_BUILD_STATUS.md`. The dated rehearsal in `docs/testing/2026-12-16-clean-install-rehearsal.md` and session 228 close-out record the earlier failure. The protection advice in `docs/2026-12-13-mac-secrets-list.md` and `docs/2026-12-13-lost-mac-runbook.md` assumes Find My is on. Declining it leaves remote lock and erase unavailable.
- Confirm the flow in a real account at the next owner-led setup. Static hook checks cannot prove what arbitrary programs do at runtime. Ambiguous network activity still needs review.

## For the reconcile
**Scoreboard:** Built and exercised with fixtures. Record 493 passing local checks and the remaining real-account trial.
**Open items resolved:** KIT-666.
**New open items:**
- `new-1` — Check the other runtime-dependent Codex callers above before starting workers without Orca’s runtime. High priority. Preserve their sandbox and account checks.
- `new-2` — At the next owner-led setup, verify the one-message restart, prefixed jscpd version, grouped Orca hooks and offline preview on real tools. Medium priority.
- `new-3` — At the next protection guide revision, document the lost-device limits when Find My is declined. Medium priority.

**Decided by the project manager:** `new-oq-1` through `new-oq-5`.
**Variances:** None.
**Bugs:** Second Mac findings addressed in this session
- `new-bug-1` — The account installer stopped without an Orca runtime even when a terminal copy existed.
- `new-bug-2` — A prefix hid the exact jscpd version.
- `new-bug-3` — Declining Find My left setup waiting.
- `new-bug-4` — Repeated local events and kit examples obscured real hook decisions.
- `new-bug-5` — Closed Orca stopped the version preview.
- `new-bug-6` — Setup gave no warning about a public commit address.
