# Upgrading the kit and its tools

The loop runs on Codex, Claude Code, Orca, gstack, Ledger and the kit itself (the `zeroe-agentic` plugin). Any of them can change how a round behaves. This page says how to upgrade one without breaking the loop.

## The rule: one tool at a time

Upgrade one tool, check it, record it, and only then start on the next. Two upgrades at once leave you unable to tell which one broke something. Do it when no worker is running, so no task runs half on the old tool and half on the new one.

## The steps for each tool

**Before a manual Codex kit update**, finish or close all Codex sessions across Orca accounts. They share plugin files and a manual update can lock out open sessions. Afterwards open one new session for the [owner’s hook review](#when-codex-refreshes-the-kit-by-itself).

1. **Upgrade the one tool.** How depends on the tool (see below).
2. **Refresh every open session.** After a kit update, run `/reload-plugins` in every open Claude Code session or restart each one. Until then each keeps its old plugin hooks. Restart if the reload does not apply or if startup instructions changed. For other tool updates, restart the sessions that use them. The coordinator follows the handoff skill's "coordinator restart" steps.
3. **Check the installed hooks.** Claude and legacy Codex use `hooks/hooks.json`. For Codex [check the installed variant and a completed turn](#verify-stop-after-a-change-or-warning) before resuming work. The guard fixture tests cover rollback code. A canary run is optional on request, using the Codex runner in [coordinate tools](../skills/coordinate/2026-12-12-coordinate-tools.md).
4. **Record the new version** in the decisions log (`docs/2026-12-06-decisions.md`), in the "Pinned versions" table: the tool, its version or commit, and the date. Through a pull request, like every change.

If verification fails, pause, record the failure and investigate before considering an owner-approved rollback. Reinstalling can itself change the bundle.

## Each tool

| Tool | How it is upgraded | Whose step |
|---|---|---|
| **The kit** (`zeroe-agentic`) | [`setup-mac update`](../skills/setup-mac/SKILL.md#update-the-kit) checks both tools and refreshes changed kits. Bots stay unchanged. Use `update --check` to look only. | The person approves the preview when no worker is running. The coordinator's own `kit-behind` procedure is below. |
| **Codex** | Use the runtime supplied by Orca for the selected account. | The owner handles runtime and account changes. |
| **Claude Code** | `claude update`, with background auto-update turned off first (see "What the Claude Code docs say"). | The coordinator may run it under this procedure; the setting that turns auto-update off is a machine setting, so the owner agrees to it once |
| **Orca** | Orca's own update. Turning off Orca's automatic updates is an Orca setting. | **The owner**: Orca settings and anything inside the Orca window are the owner's |
| **gstack** | `/gstack-upgrade` to the chosen version, then `./setup --pack` with the same packs and `--include` as before (decision 4). gstack is pinned (decision 3) and never forked. | The coordinator, once the owner agrees to the new version |
| **Ledger** | The Zeroe edition comes inside the kit, so it upgrades with the kit. Project Ledger, the upstream plugin, stays on the owner's main account for their own work (decision 80). | The kit's row for the Zeroe edition; the owner for Project Ledger |

## When Codex refreshes the kit by itself

At startup, Codex 0.178.0 can refresh the kit from the branch it follows. For the legacy package even a guide edit on `main` can lead to **Hooks need review**. See [rehearsal finding 1](testing/2026-12-16-clean-install-rehearsal.md).

**Only the owner answers.** Read the full list. Choose **Trust all and continue** only if you trust every hook. Otherwise stop and ask the coordinator. Never choose **Continue without trusting** to get past the prompt. See [checklist step 10](guide/2026-12-16-second-mac-checklist.md#install-the-kit-and-review-access).

Pause worker starts. A running session can retain earlier approval information and reject changed files when Stop runs. Finish sessions across accounts before updating. The installer and updater check for Codex processes, but cannot prevent another launch or detect every renamed runtime. Run the installer only for a missing kit. Preview updates from a separate reviewed checkout and review any same-version repair. It replaces the entire kit cache. The preview reads files without launching Codex. The approved transaction checks inventory through Codex, whose listing can [initialize a legacy baseline](testing/2026-12-17-stop-hook-trust.md). Never use an install as a diagnostic. Keep Git commands, tests, editors and generated files out of the installed cache.

While Codex follows `main`, the **coordinator** should group kit merges where possible. Never delay a safety fix.

**Only the owner merges `main` into `prod`.** After the first release, the owner can approve the switch to `prod` in `setup-mac update` to reduce refreshes from everyday merges. Other bundle changes can still require review.

## Verify Stop after a change or warning

1. Keep hooks active. Check the intended account and folder. Each account can have separate approvals for a shared installation. If Codex reports untrusted or modified hooks, verify the source and explain the change before the owner reviews it in a fresh terminal. Pause on unexpected changes. Never copy approvals between accounts or edit trust records.
2. Check the source and installed variant. With updates paused, verify an ordinary completed turn in the **affected Home**. For the [skills-only package](testing/2026-12-17-codex-package.md#owner-validation-and-rollback), require working skills, no Zeroe handlers or runs, no review errors and successful expected host hooks. Check a fresh chat and a cold resume independently. For a verified legacy package require all four trusted registrations and a successful Zeroe **Stop** on that turn. A prompt, silence or listing alone leaves execution **unverified**. Keep work paused on missing evidence or an unknown variant.
3. If Stop still fails with trusted hooks, stop repeating approvals, reinstalls, chat resets and restarts. Keep work paused. Compare the account, folder, plugin root and listing before and after the turn locally. A changed bundle needs investigation. Stable listings with a failure need runtime support. Report only tool versions, whether those checks matched and the failure category. Keep paths, IDs, hashes, settings, messages and logs private.

For legacy packages with existing event metadata, the updater offers an [offline evidence check and reproduction](testing/2026-12-17-stop-hook-trust.md). It runs no Codex commands. A version preview alone cannot diagnose Stop.

## How the coordinator learns the kit is behind

Use `setup-mac update --check` for both tools. The older kit-version check reads a Claude plugin folder named after a commit and can raise a kit-behind notice. It cannot verify a Codex folder named `local`. Follow [the coordinator procedure](../skills/coordinate/2026-12-12-coordinator-session.md#the-kit-update-after-a-merge) for that notice. The updater previews any move from main to prod and keeps local sources.

## What the Claude Code docs say

Checked on 16 Dec 2026 in [Install and manage plugins](https://code.claude.com/docs/en/plugins/install), [Plugin commands reference](https://code.claude.com/docs/en/plugins/cli-reference), [Plugin loading reference](https://code.claude.com/docs/en/plugins/loading) and [Hooks reference](https://code.claude.com/docs/en/hooks#sessionstart).

- **Marketplace removal.** Removing the last settings entry for a marketplace uninstalls every plugin installed from it and can delete saved options, secrets and data. Without `--scope`, `claude plugin marketplace remove` removes it from all scopes.
- **Plugin reload.** A successful `/reload-plugins` loads the current plugin hooks for future events in that session. Check the summary for errors. Other sessions keep their hooks. The documented `SessionStart` events exclude reload, so restart to run the kit’s startup hooks again. Monitors also need a restart.

**Observed on this Mac on 16 Dec 2026.** The docs do not describe these two incidents.

- **Marketplace exception.** Normally use `setup-mac update`. When a repository with a different history replaced the old one at the same address, Claude Code refused `claude plugin marketplace update zeroe`. Check the affected plugins and get the owner's agreement first because recovery changes the Mac. Run `claude plugin marketplace remove zeroe`, add the approved source again with `claude plugin marketplace add <owner>/<repo>#<branch>`, then reinstall with `claude plugin install zeroe-agentic@zeroe`.
- **Old hooks.** A session open since 11 Dec still ran a guard the installed kit no longer registered. After `/reload-plugins` in that session, commands the old guard would have refused ran normally.

Checked on 13 Dec 2026, read from code.claude.com:

- **Installing a plugin from a branch.** "Discover and install plugins" (`/docs/en/discover-plugins`), the table of marketplace sources: a GitHub marketplace is added as `owner/repo`, and you "add `#ref` to pin a branch or tag", for example `/plugin marketplace add your-org/plugins#v1.2.0`. So moving the kit to `prod` means adding the marketplace as `<owner>/<repo>#prod`.
- **How the installed version is named.** "Plugin loading" (`/docs/en/plugins/loading`), "How Claude Code computes the version": the manifest's `version` comes first, then the marketplace entry's; with neither, a `github`, `url` or `git-subdir` source uses "the commit SHA of the source, shortened to 12 characters", and a relative path inside a Git-hosted marketplace (the kit's case, `"source": "./"`) uses "the commit SHA of the installed directory". Installed copies sit in `cache/<marketplace>/<plugin>/<version>/`.
- **Turning off plugin auto-update.** "Discover and install plugins", "Keep plugins updated": auto-update is off by default for every marketplace that is not one of Anthropic's official ones, which includes the kit's. It is turned on or off per marketplace in `/plugin`, **Marketplaces** tab. "Plugin loading", "When auto-update runs": an `autoUpdate` field on the marketplace's `extraKnownMarketplaces` entry in a settings file wins over that toggle, and `DISABLE_AUTOUPDATER=1` (or `DISABLE_UPDATES=1`) turns the whole pass off.
- **Turning off Claude Code's own auto-update.** "Set up Claude Code" (`/docs/en/setup`), "Disable auto-updates": set `DISABLE_AUTOUPDATER` to `"1"` in the `env` key of `settings.json`, and check it with `claude doctor`, whose `Auto-updates` line then reads `disabled (set by env: DISABLE_AUTOUPDATER)`. It stops only the background check: `claude update` still works. `DISABLE_UPDATES` blocks every update path, manual ones too. Homebrew installs do not auto-update at all.

Turning these settings on is a machine change on each Mac, so it is a step for the owner to agree to, and is not part of this page's work.
