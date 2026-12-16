# Set up the second Mac

## Before you start

Plug in both Macs and check internet access. Have your administrator password, phone with Orca Mobile and mobile data, and access to sign-in codes ready. Check access to Apple, Orca, GitHub, your chosen assistant and Tailscale. Start a timer and note delays. If access is missing, IT blocks a step, a screen differs or anything is unclear, stop and ask the coordinator.

[Install Orca](https://orca.dev/docs/install) for the chip shown in **About This Mac**. Skip importing settings. Sign in and register the Orca CLI in **Settings → General**. Sign in to Claude Code or Codex in Orca. You need a GitHub account. Read the [access rules](2026-12-12-kit-guide.md#every-kit-command) and [automatic actions](../../hooks/hooks.json). Sessions get full file and command access, including after a restart.

**Start fresh on each Mac.** Install tools, plugins and bots separately. Never copy logins, tokens, keys, pairing codes, trust decisions, schedules, sessions, local settings or the private `.zeroe-agentic` folder. Never sync project folders through cloud storage. Move code through GitHub and unfinished work through a handoff note. Never give an agent passwords, sign-in codes, keys or pairing links.

## The one message

Open Claude Code or Codex in Orca in a local folder outside cloud sync and client work. Replace `<owner>/<repo>` with the repository shown on GitHub.

> Set up this Mac using the kit at https://github.com/<owner>/<repo>. Use the existing local copy if it matches. Follow `skills/setup-mac/SKILL.md` from that repository. Ask before each change, tell me when you need me to act, and check the result before continuing.

The agent checks the tools, installs missing kits and sets up bots and a project. Starter setup skips phone pairing and optional tools. Ask for `setup-mac full` for extras such as gstack. A skipped step does not prove installation. After a restart, return to the same account and folder and repeat the message. If a step fails twice, stop and show the coordinator the failed step.

## What only you do

- **Review changes.** Check the folder, source and intended account first. Stop on a wrong login, existing folder of uncertain origin, unexpected or local marketplace, or missing plugin in an existing marketplace. Never remove a marketplace to retry. That can delete data. For a replaced repository, ask about [recovery](../2026-12-13-kit-upgrade-procedure.md#what-the-claude-code-docs-say). For an existing kit, request `setup-mac update --check`, then approve only the changes you want with Orca open.
- **Handle sign-ins, passwords and prompts.** Follow the agent’s instructions for Mac tools, Homebrew and GitHub. Use your chosen public Git name and [GitHub no-reply address](https://docs.github.com/en/account-and-profile/how-tos/email-preferences/setting-your-commit-email-address) before committing. This kit is public.
- **Install for Codex.** Under **Settings → AI Provider Accounts → Codex**, add and select your account. Stop if missing or **System default**. In that account’s Orca terminal, check the following privately. Never guess a blank or uncertain home.

  ```sh
  printenv CODEX_HOME
  codex login status
  ```

  Keep the shell open in the reviewed kit folder. Pause new starts. Finish or close **all Codex sessions across accounts** before installing or updating shared plugins. Run the [one command the agent prepares](../../skills/setup-mac/SKILL.md#install-or-update-the-kit-for-orca-codex) there yourself. A compatible copy from ChatGPT or Homebrew works for installation. If you need Orca’s own copy, choose **Settings → Agents → Codex → Install**. Orca 1.4.310 can hide Install while it detects another copy. On the second Mac the owner temporarily moved ChatGPT out of Applications, clicked Install and put it back. Never let an agent move or change apps. If unsure or another copy is still detected, stop and ask the coordinator.
- **Review trust.** Keep hooks active. Restart the tools you use in the reviewed folder, opening just one Codex session.

  ```sh
  codex --dangerously-bypass-approvals-and-sandbox
  claude --dangerously-skip-permissions
  ```

  Check each new folder and account, including worker accounts. In Claude choose **Yes, I trust this folder** only if you do. At **Hooks need review**, read every action and choose **Trust all and continue** only if you trust them all. Otherwise stop. Codex can [refresh on startup](../2026-12-13-kit-upgrade-procedure.md#when-codex-refreshes-the-kit-by-itself). Even guide edits on `main` can trigger another review. Once the owner releases, preview and approve the switch to `prod` for releases only. For Claude, decide separately for each active **NETWORK** entry. Ask if unsure.
- **Protect the Mac.** In System Settings turn on **Privacy & Security → FileVault**. Keep the recovery key private. Under **Lock Screen**, require a password **Immediately**. Choose **your name → iCloud → Find My Mac** for remote lock and erase. If you decline, have the agent record your choice. In full setup choose your update timing under **General → Software Update → Automatic updates**. Automatic installation can restart unattended work.
- **Create the bots.** In **Orca Home → Bots → Create bot**, use the proposed orchestrator details and open its chat. Click **Create bot** on the Knowledge card. Resume pending cards to avoid duplicates. Review instructions and trust previews before approving. Keep client data out of shared chats.

## Connect the two Macs and the phone

1. Use [Tailscale Personal](https://tailscale.com/pricing) only for eligible non-commercial use. If unsure, stop and ask. Install the [standalone app](https://tailscale.com/docs/install/mac) on each Mac, approve VPN prompts and sign in to the same private network. Under **Settings → CLI integration → Show me how**, click **Install Now**. Only you manage key expiry. On each Mac use the other Mac’s listed name in place of the placeholder.

   ```sh
   tailscale status
   tailscale ping <other-Mac>
   ```

2. Expect replies both ways. In **Orca → Settings → Remote Orca Servers → This computer**, choose **Share** or **Manage**, then **Another device → Tailscale → Create link**. Privately paste the link into **Add server** on the other Mac. Repeat in reverse. Check **Connected** both ways and the project’s host badge.
3. For automatic startup add Orca, Tailscale and the approved keep-awake app under **General → Login Items & Extensions**. Keep both Macs on power. **Turn Vorssaint off before unplugging, closing the lid or packing the Mac.** Unlock the disk locally after a restart. If disconnected, check power, reopen both apps, verify sign-ins and reconnect.
4. On the second Mac start mobile pairing through Orca Relay. Choose **Pair** in Orca Mobile and enter the private code. Turn off phone Wi-Fi and check the second Mac appears over mobile data. The phone needs no Tailscale. For the optional [alert test](../../skills/setup-mac/SKILL.md#only-get-pinged-when-you-are-needed), follow the Home Chat item and report the actual alert count. Check Mac notification permissions if it differs from one.

## How to check it worked

Run the line for each installed tool. Expect `zeroe-agentic@zeroe` enabled. Codex can show version `local` even for GitHub. Check `/skills` in Codex. If missing, restart once and recheck account and source.

```sh
claude plugin list --json
codex plugin list --marketplace zeroe
```

Ask for `setup-mac check`. Expect no outstanding starter steps and both bots in Orca. In the orchestrator’s Home Chat approve a private practice project on the second Mac. **Only for that new project**, in its folder, make the first pushes yourself before the agent enables the guard. Only you create or release to `prod`.

```sh
git push -u origin main
git push origin main:prod
```

For an existing approved project use `adopt-repo check` and approve additions separately. Never run two coordinators for one project. Verify one project chat, one coordinator, one approved schedule, Ledger and passing checks. After interruption, ask for `restore-sessions plan` outside client work. Verify the original chat and coordinator before approving `restore-sessions open`. Check the same run resumes. Stop on any mismatch.

In the project chat ask “Add a one-line description to this project’s README.” Answer **Needs you** on its item. Check the pull request, passing checks, coordinator merge and new line on `main`. Do not release. Record elapsed time and give the coordinator any failed check and pull request link.
