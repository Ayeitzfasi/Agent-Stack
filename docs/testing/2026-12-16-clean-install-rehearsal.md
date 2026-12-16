# Installation rehearsal · 16 December 2026

**The first Mac already had the tools. Empty folders cannot prove a clean Mac works.** Both GitHub installs matched `be97aedb710d` with 24 skills, Ledger and `hooks/hooks.json`.

A macOS sandbox confined writes to one `mktemp -d` folder. Each command used temporary `HOME`, `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `ZEROE_AGENTIC_DIR` folders, initially empty. No credentials or settings copied.

`repo` = `<owner>/Agent-Stack`. Under the installed `skills/setup-mac/`, `S` = `2026-12-13-setup-mac.py` and `U` = `2026-12-15-update-kit.py`.

| Command | Result | Evidence |
|---|---|---|
| `claude plugin marketplace add "$repo"` then `claude plugin install zeroe-agentic@zeroe` | worked | Claude Code 2.1.348. Both exited 0. |
| `claude plugin list --json` | worked | Enabled, version `be97aedb710d`. |
| `codex plugin marketplace add "$repo"` then `codex plugin add zeroe-agentic@zeroe` | worked | Orca's Codex 0.178.0. Both exited 0. |
| `codex plugin list --marketplace zeroe --json` | worked | Enabled, version `local`. Git confirmed the same commit. |
| `claude plugin marketplace list --json` and `codex plugin marketplace list --json` | worked | Both linked `zeroe` to the expected repository. |
| `python3 -I "$S" --codex-kit "$CODEX_HOME" --codex-source "$repo"` | worked | Rejected a mismatched path (2). In a simulated Orca account layout, enabled the kit on `main` with the `CLAUDE.md` fallback (0). |
| `python3 -I "$S" --starter --recheck --dry-run` | worked | Exit 1. 25 done, 2 to do (jscpd, secrets), 4 for owner, 0 blocked. |
| `python3 -I "$S" --starter --recheck --dry-run --json` | worked | Same counts. Done includes 14 skips. Three sign-ins and hook review remain. No progress file. |
| `setup-mac update --check` via `python3 -I "$U" --check` | broke | Exit 1 at the bot preview. Orca was deliberately unavailable to protect real bots. |
| `claude auth login`, `codex login`, `gh auth login`, real account setup, session starts and `--apply` | not run | Require owner access, a window, a session or machine changes. |

**Problems, most serious first**

1. **New workers can stop for hook review.** The coordinator saw “Hooks need review” after a merge on `main`. [Codex startup](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/manager.rs#L3309-L3350) refreshes Git sources. In 0.178.0 the [startup selector](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/marketplace_upgrade.rs#L211-L235) ignores [`auto_update`](https://github.com/openai/codex/pull/61286). No startup opt-out found. [Pin the Git ref with `--ref`](https://developers.openai.com/plugins/build/plugins#add-a-marketplace-from-the-cli) on a new marketplace. For this kit switch to `prod` via [setup-mac](../../skills/setup-mac/SKILL.md#L29-L38) once released. Only the owner approves hooks.
2. **The version check can stop early** when Orca is unavailable ([updater lines 418–431](../../skills/setup-mac/2026-12-15-update-kit.py#L418-L431)). Repeat with Orca open on the second Mac.

SHA-256 checks of real Claude and Codex plugin lists, settings, plugin inventory and kit profile matched immediately after the trial. A later check still matched those files. Only separate Claude CLI state differed then. Cause unknown. Only match results were printed. Trial folder removed.
