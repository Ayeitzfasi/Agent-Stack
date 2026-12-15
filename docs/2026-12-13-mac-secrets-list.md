# The secrets and sign-ins on each Mac

This checklist names categories of secrets and sign-ins a Mac may hold and where to check for them. It never holds a value, a token, a key or any part of one.

It is the source for `docs/2026-12-13-lost-mac-runbook.md`: every row here has a step there. When the kit supports a new category, add its generic location and recovery step together. Record individual accounts only in the owner’s private inventory.

Two words used below:
- A **secret** is something that proves "this is me" to a service, like a house key: a password, a token or a key. Whoever holds it can act as you.
- A **sign-in** (or session) is a secret a service gave the Mac after you logged in in the browser. The Mac keeps it so you do not log in each time.

## Scope

Use these categories on each Mac. Keep the actual inventory private. Each device has its own keys and sessions. Never copy sign-in files between Macs.

## The list

| # | Secret or sign-in | What it gives someone who has the Mac | Where it lives | Where to revoke it |
|---|---|---|---|---|
| S1 | **Orca sign-in** | Orca itself: every workspace, terminal and running agent, and the orchestration runs. | Inside the Orca app's own data on the Mac (to confirm on the Mac). | Orca's account settings (to confirm on the Mac). |
| S2 | **Orca phone pairing** (Orca Mobile, through Orca Relay) | Live control of the agents from a phone: read their screens, send them instructions. The pairing is between the Mac and the phone, so a thief with the Mac can see what the phone sends, and a thief with the phone can steer the Mac. | Orca on the Mac and Orca Mobile on the phone (`docs/2026-12-06-devices-and-network.md`). | Orca's mobile pairing screen, and the Orca Mobile app on the phone (exact place to confirm on the Mac). |
| S3 | **Claude sign-in, the home account** (if configured for connectors) | Claude Code as you: start agents that run commands on the Mac and spend the account's usage and extra-usage credit. | Claude Code's sign-in for the default config folder `~/.claude`, stored in the macOS keychain (exact keychain entry to confirm on the Mac). `claude auth status` shows whether it is signed in. | claude.ai, Settings: sign out of every session (exact label to confirm), then change the password if the account has one. |
| S4 | **Claude sign-in, the worker account** (if configured for Claude workers) | The same as S3, for the worker account. | The worker account's Orca profile folder, the `orcaProfileHome` named for the `worker` role in the owner's profile (see `templates/2026-12-11-profile.example.json`), and the keychain (to confirm on the Mac). | The same page as S3, signed in as the worker account. |
| S5 | **GitHub CLI sign-in** (`gh`) | Your GitHub account: push branches, open and merge pull requests, read every private repo, change repo settings the token's scopes allow. The Mac's pre-push guard stops pushes to `main` and `prod`, but a thief can turn it off. | The macOS keychain, put there by `gh auth login` (`skills/zeroe-start/2026-12-12-mac-check.py` checks it with `gh auth status`). Its config folder is `~/.config/gh/` (to confirm on the Mac whether the token is in the keychain or in that folder). | GitHub, Settings, Applications, Authorized OAuth Apps: revoke "GitHub CLI" (`https://github.com/settings/applications`). |
| S6 | **git's saved login** (what `git push` uses) | The same as S5. | git's credential helper: either `gh` (set by `gh auth setup-git`) or the macOS keychain helper (`osxkeychain`). Which one is to confirm on the Mac. | Revoking S5 covers it when `gh` is the helper. If it is a separate token: GitHub, Settings, Developer settings, Personal access tokens (`https://github.com/settings/tokens`). |
| S7 | **GitHub web sessions** in the Mac's browsers | Your GitHub account in the browser, with no password asked. | The browsers' cookies (Chrome, Safari, Aside). | GitHub, Settings, Sessions (`https://github.com/settings/sessions`): revoke each session from that Mac. |
| S8 | **SSH keys for GitHub**, if any | Push and pull with git over SSH. | `~/.ssh/` (the repo does not record any; the setup does not need SSH, `docs/2026-12-06-devices-and-network.md`). To confirm on the Mac. | GitHub, Settings, SSH and GPG keys (`https://github.com/settings/keys`). |
| S9 | **claude.ai connector: Atlassian** (Jira and Confluence) | Read and write Confluence pages and Jira tickets as you, through any Claude session on the home account. | On claude.ai, attached to the home account (Settings, Connectors), not in a Mac file. The Mac reaches it through the S3 sign-in. | claude.ai, Settings, Connectors: disconnect Atlassian. Then Atlassian, Account settings, Connected apps (`https://id.atlassian.com/manage-profile/apps`) and Security, "Log out of all devices" (`https://id.atlassian.com/manage-profile/security`). |
| S10 | **claude.ai connector: Cloudflare**, once used (the context graph's databases) | Read and change Cloudflare resources as you, including databases. The existing Zeroe database must never be touched. | On claude.ai, attached to the home account. | claude.ai, Settings, Connectors: disconnect Cloudflare. Then Cloudflare, My Profile, API Tokens (`https://dash.cloudflare.com/profile/api-tokens`): roll or delete any token made for it. |
| S11 | **Other claude.ai connectors** on the home account (the repo names a Slack MCP server only as an option for the Ledger's notifier) | Whatever each connector reaches, as you. | On claude.ai, attached to the home account. Which connectors are on is to confirm on claude.ai. | claude.ai, Settings, Connectors: disconnect each one, then sign out of that service's other sessions. |
| S12 | **Cloudflare sign-in on the Mac** (`wrangler`), once used for preview deploys | Deploy to Cloudflare Pages or Workers as you. | `wrangler`'s config folder in the home folder (to confirm on the Mac; the repo records no `wrangler login` yet). | Cloudflare, My Profile, API Tokens (`https://dash.cloudflare.com/profile/api-tokens`), and log out of Cloudflare's other sessions. |
| S13 | **Codex sign-in, your own** (the Codex app) | OpenAI's Codex as you: spend the account's credit, read and change code. | `~/.codex` (`docs/2026-12-08-codex-control.md`). | The OpenAI account's security settings: log out of all devices (exact page to confirm). |
| S14 | **Codex sign-in, the workers' Codex home** | The same as S13. | The workers' own Codex home, the folder `usage.py codex-paths` names, set through `CODEX_HOME` (decision 66). It is never `~/.codex`. | The same page as S13. |
| S15 | **The usage receiver's key** | Little off the Mac: the receiver listens only on the Mac itself (`127.0.0.1:4318`). On the Mac, it lets a program send false usage numbers into the report. | `~/.zeroe-agentic/usage/receiver-key` (readable by the Mac's user only), and Claude Code's setting `OTEL_EXPORTER_OTLP_HEADERS` in the `env` block of `~/.claude/settings.json` (`skills/usage-report/SKILL.md`). Not switched on yet. | Nothing to revoke at a service: each Mac has its own key. A replacement Mac makes a new one when its receiver first runs. |
| S16 | **A project's development keys** (the secrets folder) | Whatever each project's keys reach: test databases, third-party APIs, preview deploys. | `~/.zeroe-agentic/secrets/<repo>/.env`, made by `/setup-mac`, private to the Mac's user. Each project's `.env` links there (the template's `scripts/setup.sh`). Each project's `.env.example` names the keys, without values. | At each key's own provider: the provider named in the project's `.env.example`. Roll every key in every project folder. |
| S17 | **Ledger notifier webhooks**, if turned on | Post messages into the chat channel the webhook names. | An environment variable whose name the project's `.ledger/ledger.json` gives under `notify.<name>.webhookEnvVar`. Every notifier is off by default. | In Slack or Google Chat, delete the webhook and make a new one. |
| S18 | **Tailscale**, once used (it waits until the second Mac, decision 14) | Reach the other Mac over the private network, as if on the same home wifi. | The Tailscale app on the Mac. | Tailscale admin console, Machines (`https://login.tailscale.com/admin/machines`): remove the lost Mac. |
| S19 | **The Apple account** (Find My, iCloud, the keychain's sync) | Find My and iCloud as you; if iCloud Keychain sync is on, the synced passwords. | macOS, System Settings, your name. | `https://www.icloud.com/find` to lock or erase; Apple account settings to change the password and remove the Mac from the trusted devices. |
| S20 | **The FileVault recovery key** | Unlock the Mac's disk without the password. | Wherever you saved it when FileVault was turned on (`/setup-mac`'s FileVault step says: somewhere safe, never in a repo). Not on the Mac. | Not revoked; it only matters with the Mac in hand. Erase the Mac with Find My (runbook step 11). |
| S21 | **macOS keychain items** the rows above use | The keychain unlocks with the Mac's password. With the Mac locked and FileVault on, a thief cannot read it. | The login keychain on the Mac. It holds at least S3, S4 (to confirm), S5 or S6, and saved browser passwords if any. | Covered by revoking each row above at its service; the keychain itself goes when the Mac is erased. |

## What keeps these safe while the Mac is closed

`/setup-mac` checks three macOS settings on every run (`skills/setup-mac/SKILL.md`, stop 2):
- **FileVault** is on: the disk is locked, like a safe, until someone types the password.
- **Screen lock**: the screen locks and asks for the password straight away.
- **Find My Mac** is on: you can find, lock or erase the Mac from another device.

With all three on, a Mac that is lost while shut or locked keeps these secrets out of reach. The runbook is for when that may not hold: the Mac was open, or you are not sure.

## Verification checklist

Use these nine checks during the [lost-Mac rehearsal](../KIT_OPEN_ITEMS.md#the-eight-left-out-tasks). Record findings privately.
- O1. Where Orca keeps its sign-in (S1) and where to revoke it, and where the phone pairing is undone, on the Mac and from the phone (S2).
- O2. The exact keychain entries for the Claude sign-ins (S3, S4), and whether the worker account's sign-in sits in its Orca profile folder, the keychain, or both.
- O3. The exact claude.ai label for signing out of every session (S3, S4).
- O4. Whether `gh` keeps its token in the keychain or in `~/.config/gh/` (S5), and which credential helper git uses (S6).
- O5. Whether `~/.ssh/` holds a key added to GitHub (S8).
- O6. Which claude.ai connectors are on for the home account (S11).
- O7. Whether `wrangler` is signed in on the Mac (S12).
- O8. The exact OpenAI page to log out of all devices (S13, S14).
- O9. Any sign-in a plugin keeps (for example the Vercel plugin) that the repo does not record.
