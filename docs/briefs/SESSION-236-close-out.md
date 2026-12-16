# Session 236 — Project bot setup and guidance

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-236-project-bot-guidance.md](./BRIEF-session-236-project-bot-guidance.md) · **Branch:** `session-236-kit672-project-bot-guidance`
**Disposition:** DONE, not merged yet. Offline verification only.
**PR:** #15 — "Session 236: Start setup in one verified project bot Home"
**Effort:** Not measured. No session totals available.

## What changed
- Setup, welcome, new-project and adoption use one private Home and the existing project-bot skill on request.
- The updater and old shared bot commands leave existing bots, trust and ownership unchanged.
- The guides, map, project instructions and bot notes describe owner-only hook review and conditional handover.
- Temporary fixtures and instruction checks cover first install, repeat setup, upgrades, stale Home and consent.

## Business rules
- Project setup: One requested manager in private Home. Client and unknown ownership remain read-only (`skills/setup-mac/SKILL.md`).
- Legacy updates: Keep existing bots and trust unchanged (`skills/setup-mac/2026-12-15-update-kit.py`).
- Home refresh: Require direct owner permission, a clean checkpoint and supported handover before changing Home (`skills/setup-mac/SKILL.md`).

## Tests

Pass counts before and after. Zero failures in each complete run.

| Script | Before | After | Last output line (before → after when different) |
|---|---:|---:|---|
| `bash skills/2026-12-12-test-skill-options.sh` | 106 | 106 | `skill options: 106 passed, 0 failed` |
| `bash skills/project-bot/test-project-bot.sh` | 29 | 30 | `project bot: 29 passed, 0 failed` → `project bot: 30 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-13-test-setup-mac.sh` | 147 | 147 | `setup-mac: 147 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-14-test-bots.sh` | 65 | 26 | `bots: 65 passed, 0 failed` → `bots: 26 passed, 0 failed` |
| `bash skills/setup-mac/2026-12-15-test-update-kit.sh` | 56 | 53 | `kit update: 56 passed, 0 failed` → `kit update: 53 passed, 0 failed` |
| `bash skills/adopt-repo/2026-12-12-test-repo-setup-check.sh` | 57 | 57 | `57 passed, 0 failed` |
| `bash skills/zeroe-start/2026-12-12-test-mac-check.sh` | 27 | 27 | `mac check: 27 passed, 0 failed` |
| `bash hooks/2026-12-12-test-core-rules.sh` | 43 | 43 | `core rules hook: 43 passed, 0 failed` |
| `bash skills/discovery/2026-12-12-test-discovery-templates.sh` | 113 | 113 | `discovery templates: 113 passed, 0 failed` |
| `bash skills/coordinate/2026-12-06-test-coordinate.sh` | 1591 | 1591 | `All checks passed.` |

The revised bot test on the old setup failed as expected, ending `bots: 0 passed, 26 failed`. The counts changed because shared card installation, trust and repair were retired. New fixtures test no writes, enabled and missing kit listings, repeats, edited bots and wrong Home IDs. Instruction checks cover the owner journey and consent gates.

- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed from cache. Baseline and final code both had 235 matches (3.3%), no new copies. Last lines `time: 189.602ms` and `time: 260.006ms`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and the repeat with private `--words` passed 2/2. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.` The first scan flagged a scratch fixture path, now relative to the isolated HOME.
- Local Markdown check across changed instructions and guides ended `Relative links and anchors: 155 passed, 0 failed`.
- Live and paid evaluations were not run under the Codex-only task. The commands for the affected cases are
  - `claude plugin eval . --case 'setup-mac-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` (not run)
  - `claude plugin eval . --case 'new-project-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` (not run)
  - `claude plugin eval . --case 'adopt-repo-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` (not run)

## Decisions
- new-oq-1. Where should setup verify management? Reuse /project-bot instead of another inventory because it already checks conflicts, evidence and consent. Undo by reverting the setup references.
- new-oq-2. How should older callers behave? Keep the old command as a no-op instead of removing it or rewriting marked files. Older updaters call the new copy and markers can survive edits. Undo through a reviewed revert of the compatibility and updater changes.
- new-oq-3. How should stale chats resume? Check a fresh terminal and require supported /coordinate handover instead of a reset. Installed Orca help says an old Home cannot receive mail. Withdraw the optional new-chat step if continuity cannot be established.

## Open items
No live install, bot creation, hook review, transfer or worker trial. Verify installed Home support before use. KIT-671 owns binding. The setup skill is used only when available.

## For the reconcile
**Scoreboard:** Mark KIT-672 setup guidance Current at reconciliation. Keep installation and live handover unverified.
**Open items resolved:** KIT-672.
**New open items:** None.
**Decided by the project manager:** new-oq-1, new-oq-2, new-oq-3.
**Variances:** None.
**Bugs:** None.
