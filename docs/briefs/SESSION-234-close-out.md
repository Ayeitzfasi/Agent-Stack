# SESSION-234 — Set up Orca on request — Close-out

**Date:** 2026-12-17 · **Brief:** [BRIEF-session-234-project-bot-setup.md](./BRIEF-session-234-project-bot-setup.md) · **Branch:** `session-234-kit673-project-bot-setup`
**Disposition:** **DONE**, not merged yet. KIT-673 passed isolated checks.
**PR:** #12 — "Session 234: Let project bots set up Orca on request"
**Effort:** Not measured. No session totals available.

## What changed
- `skills/project-bot-setup/SKILL.md` guides an existing bot through requested changes in Home using the installed Orca help and bundled automation and bot guides.
- `2026-12-17-plan.py` in the same directory compares redacted observations without calling Orca.
- `test-project-bot-setup.sh` and `2026-12-17-test-project-bot-setup.sh` in that directory exercise the planner and check the instructions.

## Business rules
- Setup scope: Only the owner in this project's private Home can request a change for this bot and its bound project (`skills/project-bot-setup/SKILL.md`).
- Schedule delivery: Stage changes disabled and verify the trigger and Home destination before activation (`skills/project-bot-setup/SKILL.md`).
- Connector consent: The bot may offer a connection. The owner handles sign-in, permissions, trust, approvals and spending (`skills/project-bot-setup/SKILL.md`).

## Tests
- `test -s skills/project-bot-setup/SKILL.md` passed 1/1 silently.
- `bash skills/project-bot-setup/test-project-bot-setup.sh` runs `skills/project-bot-setup/2026-12-17-test-project-bot-setup.sh` for CI discovery. The first run stopped at the missing planner before implementation. The first complete run ended with `project-bot-setup: 75 passed, 0 failed`. The expanded suite ended with `project-bot-setup: 91 passed, 0 failed`.
- `bash skills/2026-12-12-test-skill-options.sh` went from `skill options: 102 passed, 0 failed` to `skill options: 106 passed, 0 failed`.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` passed before and after. A second local check with a private name and account list piped to `--words /dev/stdin` also passed. All three ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` passed 1/1 offline from cache. No copies involved a new file. Last line `time: 134.858ms`.
- Repeat duplicate check including the close-out passed 1/1 with no copies involving new files. Last line `time: 141.113ms`.
- `git diff --check origin/main...HEAD` passed 1/1 silently.
- **Not run** — live `/project-bot-setup` or `claude plugin eval . --case 'project-bot-setup-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`. The dispatch requires isolated fixtures and Codex only. There are no model cases for this skill.

## Decisions
- `new-oq-1`. How should setup be tested? Use an offline comparison helper with synthetic observations over a live command wrapper. Tests cannot reach Orca. Replace the helper if a native preview covers the same checks.
- `new-oq-2`. Where should runs and results go? Choose explicit Home chat for both over inherited destinations or external copies. This keeps a scheduled result in the owner's chat even for event triggers. To expand delivery later, add explicit destination authorization and readback tests.
- `new-oq-3`. Which settings may the bot change? Use the supported repository visibility override when permitted and give owner steps for UI preferences. Global edits would affect unrelated projects. Restore the previous override or switch value to undo.

## Open items
Live operation remains unverified by design. KIT-670 covers creation and KIT-671 covers execution. KIT-672 covers the transition in guidance, including the owner-only Orca settings rule in `CLAUDE.md`. Keep that restriction wherever it applies. Refresh skill counts in `docs/KIT_BUILD_STATUS.md` and `evals/README.md` at reconciliation or guide refresh. The counts in `docs/2026-12-15-codex-skill-map.md` and `docs/testing/2026-12-16-clean-install-rehearsal.md` describe earlier installs.

## For the reconcile
**Scoreboard:** Built and exercised with isolated fixtures. Record 91 passing setup checks and the live verification limit.
**Open items resolved:** KIT-673.
**New open items:** None.
**Decided by the project manager:** `new-oq-1` through `new-oq-3`.
**Variances:** None.
**Bugs:** None.
