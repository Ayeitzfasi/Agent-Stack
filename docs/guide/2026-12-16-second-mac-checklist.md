# Set up the second Mac

An agent is the assistant on the second Mac. The coordinator leads one project.

**Only you, the owner, can do these parts**

- First, approve software, sign in and handle passwords and Mac permissions.
- Next, verify the folder and account, read every automatic action and decide what to trust.
- Then connect the Macs, create the bots, pair the phone and choose notification settings.
- Last, approve the practice project and its schedule. Only you create or release to `prod`, the live branch.

Start a timer. Keep a note of delays and unexpected stops. Never send passwords, codes, keys or pairing links to an agent. If a screen differs or a step is unclear, **ask the coordinator**. [Owner rules](2026-12-12-kit-guide.md#what-always-stays-yours) · [Move checks](../../KIT_OPEN_ITEMS.md#L14-L15)

## Prepare and install the tools

1. **You — get ready.** Plug in both Macs. Check internet access on each. Have Mac administrator rights and your password ready. Have your phone ready with Orca Mobile and mobile data. Check access to Apple, Orca, GitHub, Claude, ChatGPT and Tailscale. Confirm you can receive sign-in codes. If access is missing or blocked by IT, stop. [Devices](../2026-12-06-devices-and-network.md) · [Setup steps](../../skills/setup-mac/2026-12-13-setup-mac.py#L98-L165)

2. **You — install Orca.** Check [Apple menu → About This Mac](https://support.apple.com/en-us/116943). On the [Orca download page](https://orca.dev/docs/install) choose **Apple Silicon** for Chip or **Intel** for Processor. Open the download, install Orca and open it. Review any access prompts. Skip importing settings. Sign in if asked. In **Settings → General → Orca CLI**, register the command. Open Terminal, the Mac app for typing commands. Run `orca status --json`.

   Expect a status report. If it fails, keep Orca open and try a new Terminal window. [Orca commands](https://orca.dev/docs/cli/overview)

3. **You — install Git and Python.** Git tracks files. Python runs the kit checks. In Terminal run `xcode-select --install` and approve the installer. If already installed, continue. Run `git --version` and `python3 --version`.

   Expect a Git version and Python 3. If Python is missing, do step 4, run `brew install python@3.14` and check again. If Git is missing, finish the installer before continuing. [Kit checks](../../skills/zeroe-start/2026-12-12-mac-check.py#L76-L93) · [Python](https://formulae.brew.sh/formula/python@3.14)

4. **You — install Homebrew.** This installs other tools. Copy the command under **Install Homebrew** on [brew.sh](https://brew.sh/) into Terminal. Read the changes, enter your Mac password if asked and follow the printed **Next steps**. In a new window, `brew --version` should print a version. If missing, recheck those Next steps. [Setup instructions](../../skills/setup-mac/2026-12-13-setup-mac.py#L156-L167)

5. **You — connect GitHub.** Run `brew install gh`, then `gh auth login`. Choose GitHub.com, HTTPS and browser sign-in. Agree to use GitHub for Git when asked.

   Check `gh auth status` shows the intended login. If wrong, stop before downloading anything. For [first-time Git setup](https://git-scm.com/book/en/v2/Getting-Started-First-Time-Git-Setup), replace the quoted examples in `git config --global user.name "Public name"` and `git config --global user.email "Private email"` with your chosen name and [GitHub no-reply email](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address). Check with `git config user.name` and `git config user.email` on the Mac. [GitHub sign-in](https://docs.github.com/en/get-started/git-basics/caching-your-github-credentials-in-git)

6. **You — install Claude Code.** Run `brew install --cask claude-code`, then `claude auth login`. Finish in the browser. Run `claude auth status`. Expect a signed-in account. If the command is missing, reopen Terminal. [Claude installation](https://code.claude.com/docs/en/setup) · [Sign-in checks](../../skills/setup-mac/2026-12-13-setup-mac.py#L98-L124)

7. **You — connect Codex in Orca.** Follow [Orca’s Codex setup](https://orca.dev/docs/agents/codex). If Codex is missing, [OpenAI](https://github.com/openai/codex#installation) provides `brew install --cask codex`. In **Settings → AI Provider Accounts → Codex → Add Account**, sign in through the browser. Select that account in the status bar. Use the copy of Codex that Orca supplies for that account.

   In its terminal, check `codex --version` and `codex login status`. Expect a version and a signed-in account. If the account is missing or says **System default**, stop and ask the coordinator before using the account installer. [Account selection](https://orca.dev/docs/agents/codex-hot-swap)

## Install the kit and review access

8. **You — check for an older kit.** A marketplace lists add-ons. In the intended terminals run `claude plugin marketplace list --json` and `codex plugin marketplace list --json`. Look for `zeroe` and check its source against the GitHub page. Use just the two `plugin list` commands in step 9 to check for `zeroe-agentic@zeroe`. When asked for the repository below, enter `<owner>/Agent-Stack`. Replace `<owner>` with the owner shown on GitHub.
   - No `zeroe` entry for a tool? Install fresh for that tool in step 9.
   - Already installed from the same repository? Keep Orca open. Ask the agent for `setup-mac update --check`. If the source and preview look right, request `setup-mac update` and approve only the changes you want. Close all Codex sessions across accounts before applying. Use step 9 only for missing tools.
   - Wrong source, local folder or missing plugin in an existing marketplace? Stop. If a Claude marketplace refresh fails because the GitHub repository was replaced at the same location, install fresh after an owner-approved recovery. Ask the coordinator to check the [recovery procedure](../2026-12-13-kit-upgrade-procedure.md#what-the-claude-code-docs-say) first. Removing a marketplace can delete data. The Codex installer keeps an existing source. [Kit updates](../../skills/setup-mac/SKILL.md#update-the-kit)

9. **You — install from GitHub.** In Terminal, in a local folder outside cloud sync, run the lines for each missing tool. For Orca Codex, check the selected account's `CODEX_HOME` with `printenv CODEX_HOME` before closing all Codex sessions. Keep that terminal open. If blank or uncertain, ask the coordinator. If an Agent-Stack folder already exists, stop and check its source. [Get started](../../README.md#get-started) · [Orca installer](../../skills/setup-mac/SKILL.md#install-or-update-the-kit-for-orca-codex) · [GitHub download](https://cli.github.com/manual/gh_repo_clone)

   **Claude Code**
   ```sh
   printf 'GitHub owner/repository: ' && read -r repo &&
   claude plugin marketplace add "$repo" &&
   claude plugin install zeroe-agentic@zeroe &&
   claude plugin list --json
   ```

   **Orca Codex**
   ```sh
   printf 'GitHub owner/repository: ' && read -r repo &&
   gh repo clone "$repo" && cd Agent-Stack
   ```

   Check the download succeeded and review the kit before running this in the same terminal.

   ```sh
   python3 -I skills/setup-mac/2026-12-13-setup-mac.py --codex-kit "$CODEX_HOME" --codex-source "$repo" &&
   codex plugin list --marketplace zeroe --json
   ```

   Both lists should show `zeroe-agentic@zeroe` enabled. Codex may say `local` even for a GitHub install. If either is missing, recheck the account and source. Never point the command at a guessed folder.

10. **You — review trust before starting work.** The kit gives sessions full file and command access. Read the [access rules](2026-12-12-kit-guide.md#every-kit-command) and [automatic actions](../../hooks/hooks.json) first. In the reviewed folder start one Codex tab with `codex --dangerously-bypass-approvals-and-sandbox`. Restart Claude with `claude --dangerously-skip-permissions`. Keep hooks active. Codex asks about each new folder. Check the path and account before accepting. For Claude, use the arrow keys to select **Yes, I trust this folder** and press **Enter** only if you trust it. Repeat for each separate worker account.

    Hooks are commands that run automatically. At **Hooks need review**, read the entire list. Choose **Trust all and continue** only if you trust every action. Otherwise stop and ask the coordinator.

    Check `/skills` in Codex, then type `$zeroe-agentic:zeroe-start`. In Claude type `/zeroe-agentic:zeroe-start`. Expect a Mac check and a next step. If missing, restart once and recheck the lists.

    **Expect another review after each kit change on `main`.** Starting Codex can refresh the kit automatically. The [startup refresh](https://github.com/openai/codex/blob/rust-v0.178.0/codex-rs/core-plugins/src/manager.rs#L3433-L3469) replaces changed copies. Even a guide change can bring back the prompt. Once the owner publishes `prod`, request the update preview in step 8 and approve the switch to `prod` to receive only owner releases. Review the full list again when prompted. [Why this happens](../testing/2026-12-16-clean-install-rehearsal.md) · [Hook trust](https://developers.openai.com/codex/hooks)

11. **Agent on the second Mac — check, then fill gaps.** Ask for `setup-mac check`, then `setup-mac`. Review each proposed change. You handle sign-ins and any administrator prompt. Look for the list of missing steps. The agent checks Node, duplicate detection, the included Zeroe Ledger, private storage and the push guard where applicable.

    Ask it to show each Claude hook marked **NETWORK**. Decide separately whether each may send data. If unsure, stop. A row marked “skipped” still counts as done. The starter skips phone setup and optional tools. Ask for `setup-mac full` only if you want the extra checks, including gstack for browser work. If IT blocks a step or it fails twice, stop and ask the coordinator. [Setup order](../../skills/setup-mac/SKILL.md#the-loop)

12. **You — check Mac protection.** In **System Settings** open **Privacy & Security → FileVault → Turn On** if needed. Store the recovery key privately. Under **Lock Screen**, require the password **Immediately**. Under **your name → iCloud → Find My Mac**, turn it on.

    For full setup, review **General → Software Update → Automatic updates → Install macOS updates** and choose when to install updates. The kit asks you to turn automatic installation off to avoid unattended restarts. Ask the agent to recheck. Expect no blocked or outstanding starter steps. If a setting disagrees, show the agent which row failed, never the key. [Mac prompts](../../skills/setup-mac/2026-12-13-setup-mac.py#L239-L277)

## Connect the devices and try a project

13. **You — connect both Macs.** Tailscale connects the two Macs privately. Use Tailscale Personal only for [eligible non-commercial use](https://tailscale.com/pricing). If unsure, ask the coordinator before proceeding. On each Mac install the [standalone app](https://tailscale.com/docs/install/mac), follow the VPN prompts and sign in to the same private network. In Tailscale **Settings → CLI integration → Show me how → Install Now**, approve the command.

    Run `tailscale status`, then `tailscale ping <other-Mac>` using the other Mac's listed name. Repeat in reverse. Look for a reply both ways. If missing, check both Macs are awake and signed in. Only you manage key expiry. [Tailscale commands](https://tailscale.com/docs/reference/tailscale-cli)

14. **You — check Orca both ways.** On the first Mac open **Settings → Remote Orca Servers**. Under **This computer** choose **Share** (or **Manage**) → **Another device**, select the Tailscale connection and choose **Create link**. Privately copy the access link.

    On the second Mac open the same settings, choose **Add server**, paste the link and choose **Add server**. Repeat with roles reversed. Look for **Connected** in both directions. Once a project exists, check its host badge in the sidebar. If disconnected, select **Connect** and recheck step 13. [Remote Orca Servers](https://orca.dev/docs/remote-servers)

15. **You — keep the hosts reachable.** In **System Settings → General → [Login Items & Extensions](https://support.apple.com/en-gb/guide/mac-help/mtusr003/mac)**, click **+**, select Orca and click **Add**. Repeat for Tailscale and the approved keep-awake app. Check all three appear. If you need Vorssaint installation help, ask the coordinator. Keep both Macs on power. Switch Vorssaint off before unplugging or closing the lid. After any restart unlock the disk locally. If a host is offline, check power and reopen both apps. [Power and login](../2026-12-06-devices-and-network.md#staying-awake)

16. **You and the agent — make two bots.** Ask the agent to continue `setup-mac`. In **Orca Home → Bots → Create bot**, enter the proposed orchestrator details, click **Create bot** and open its chat. On the Knowledge card, click **Create bot**. Approve the instructions and trust previews only after reading them.

    The agent checks `orca bot list --json` for both names. The orchestrator manages projects. Knowledge gathers facts. If a card is pending, resume it instead of creating a duplicate. Keep client data out of shared chats. [Bots](../../skills/setup-mac/SKILL.md#bots-and-first-project)

17. **You — pair the phone.** Open the second Mac's Orca account or status menu and start mobile pairing through **Orca Relay**. In Orca Mobile choose **Pair** and enter the private code.

    Turn phone Wi-Fi off. Expect to see the second Mac over mobile data. If missing, check Orca is open and signed in. The phone needs no Tailscale. [Mobile pairing](https://orca.dev/docs/mobile)

18. **You and the agent — test one notification.** In **Orca → Bots → orchestrator → Home Chat**, open **Only get pinged when you are needed**. In **Settings → Notifications**, turn **Agent task complete** and **Terminal bell** off and **Agent needs input** on. Choose **Ready** and switch apps.

    Expect one alert. Reply **One** on that item and confirm it closes. Otherwise report the actual count and check **System Settings → Notifications → Orca → Allow notifications**. [Notification test](../../skills/setup-mac/SKILL.md#only-get-pinged-when-you-are-needed)

19. **You and the agent — connect one project.** In the orchestrator’s Home Chat request `new-project` for a private practice project. Approve the name and creation. Keep the project on the second Mac. Only for this new project, in its folder, run `git push -u origin main` then `git push origin main:prod`. The agent checks both branches before enabling the push guard.

    For an existing approved project use `adopt-repo check` first and approve additions separately. Never run two coordinators for one project.

    Expect one project chat, one coordinator, one schedule you approved, Ledger and green setup checks. If any are missing or duplicated, pause and ask the coordinator. [New project](../../skills/new-project/SKILL.md#the-order-decision-37) · [Existing project](../../skills/adopt-repo/SKILL.md) · [Run and chat](../2026-12-06-agentic-loop.md#set-up-the-project-run-and-chat)

20. **You and the agent — prove the loop works.** In that project chat ask “Add a one-line description to this project's README.” Open the pull request link to see the proposed change. If **Needs you** appears, answer on that item and check work resumes.

    Expect passing checks, the coordinator's merge into `main` and the line in GitHub's README. If it stalls, give the coordinator the link and failed check. Do not release. Record elapsed time and any stops. [Practice](2026-12-12-kit-guide.md#the-practice-run) · [Merge rules](2026-12-12-kit-guide.md#how-the-loop-works)

## What stays separate

**You — start fresh on each Mac.** Install the tools, plugins and bots separately. Keep trust decisions, schedules, sessions and local settings on their own Mac. Never copy logins, tokens, keys, pairing codes or the kit's private `.zeroe-agentic` state folder from the first Mac. Move code through GitHub and unfinished work through a handoff note. Never sync a project folder through cloud storage.

After a restart open a terminal in a folder with no client work. Ask the agent for `restore-sessions plan`. Verify the original project chat and coordinator before resuming. If the original session was interrupted, request `restore-sessions open` after confirming the plan. Ask the agent to verify the coordinator still leads the same run. If the details disagree, ask the coordinator. [What does not sync](../2026-12-06-devices-and-network.md#what-does-not-sync) · [Recovery](../2026-12-06-agentic-loop.md#start-or-recover-a-coordinator) · [Restore](../../skills/restore-sessions/SKILL.md)
