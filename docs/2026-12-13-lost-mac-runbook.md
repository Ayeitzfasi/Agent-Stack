# What to do when a Mac is lost or stolen

Use this when a Mac running the kit is lost or stolen.

A stolen Mac can do two kinds of harm. It holds live control of the agents (Orca and Claude), and it holds sign-ins to GitHub and other services. This runbook cuts both off, in order: first the agents, then GitHub, then the rest, and last the Mac itself.

What to revoke comes from the list of secrets, `docs/2026-12-13-mac-secrets-list.md`. Each step below names the rows it covers (S1, S2 and so on). Every row on that list has a step here.

Some words, explained once:
- To **revoke** is to cancel a sign-in or key at the service, so the copy on the Mac stops working. Like changing the locks: the old key still exists, but opens nothing.
- A **token** is a long code a service gives the Mac after you sign in. It works like a password for that one app.
- A **session** is one signed-in place: a browser, an app, a terminal.
- A **connector** is a link from your Claude account on claude.ai to another service, such as Atlassian, so Claude can read and write there as you.

## Before you start

- Do this from another device you trust: the other Mac, or a phone. Not from a shared computer.
- Keep this page and the secrets list open side by side.
- Write down the time you start. GitHub's and Atlassian's logs let you see what happened before you revoked.
- If you think the Mac is open and unlocked right now, you may lock it with Find My first (step 11, "Lock" only). Locking can be undone. Erasing stays last, because after an erase Find My can no longer show where the Mac is.
- Places marked "to confirm" are not yet checked on a Mac. Do your best there, and note what you found, so the list can be fixed.

## The steps, in order

### 1. Cut the phone link and Orca (S1, S2)

Why first: Orca is where the agents run. Its phone pairing lets someone steer them.

- On your phone, open Orca Mobile and remove the lost Mac's pairing (exact place to confirm).
- From the other Mac, open Orca's account settings and sign out the lost Mac, or every session (exact place to confirm). If Orca offers no way, change the Orca account's password.

How to tell it worked: Orca Mobile no longer lists the lost Mac's workspaces. If you cannot find the setting, write it down and go on to step 2: steps 2 to 4 stop the agents' accounts anyway.

### 2. Sign out the home Claude account (S3)

Why: the home account runs the coordinator and holds the connectors.

- Go to claude.ai, signed in as the home account. Settings, Account: sign out of every session (exact label to confirm).
- If the account uses a password, change it.

How to tell it worked: on the other Mac, `claude auth status` asks you to sign in again, or claude.ai asks you to log in again. Sign back in on the device you trust.

### 3. Sign out the worker account (S4)

Why: a configured Claude worker account may have active project sessions.

- The same page as step 2, signed in as the worker account.

How to tell it worked: the same as step 2, for the worker account.

### 4. Sign out Codex (S13, S14)

Why: Codex can run code and spend credit. The Mac has two Codex sign-ins: your own, and the workers' Codex home.

- On the OpenAI account's security settings, log out of all devices (exact page to confirm).
- If the account uses a password, change it.

How to tell it worked: the OpenAI account asks you to sign in again on your trusted device.

### 5. Cut GitHub's command line sign-in (S5, S6)

Why: this sign-in can push code, open and merge pull requests, and read every private repo.

- Go to `https://github.com/settings/applications`, the "Authorized OAuth Apps" tab. Find "GitHub CLI" and press Revoke.
- Go to `https://github.com/settings/tokens`. Delete any token made on the lost Mac. If you are not sure which, delete every one you do not recognise.

How to tell it worked: "GitHub CLI" is gone from the list. On your trusted Mac, `gh auth status` now says the token is invalid; run `gh auth login` to sign that Mac back in.

### 6. Cut GitHub's browser sessions and SSH keys (S7, S8)

Why: a browser signed in to GitHub needs no password. An SSH key is a second way to push code; the setup does not use one, but check.

- Go to `https://github.com/settings/sessions`. Revoke each session from the lost Mac.
- Go to `https://github.com/settings/keys`. Delete any SSH key from the lost Mac.
- Then look at `https://github.com/settings/security-log` from the time the Mac went missing. Note anything you did not do.

How to tell it worked: no session or key from the lost Mac is listed. Anything odd in the log goes to the coordinator as a needs-you item.

### 7. Cut Atlassian (S9)

Why: the Atlassian connector reads and writes Confluence and Jira as you.

- On claude.ai, Settings, Connectors: disconnect Atlassian.
- Go to `https://id.atlassian.com/manage-profile/apps` and revoke Claude's access.
- Go to `https://id.atlassian.com/manage-profile/security` and log out of all devices.

How to tell it worked: claude.ai shows Atlassian as not connected, and Atlassian asks you to log in again. Reconnect it later from your trusted device.

### 8. Cut Cloudflare and any other connector (S10, S11, S12)

Why: Cloudflare holds the preview deploys and, from wave 5, the context graph's databases. Never touch the existing Zeroe database while you do this.

- On claude.ai, Settings, Connectors: disconnect Cloudflare, and every other connector listed there.
- Go to `https://dash.cloudflare.com/profile/api-tokens`. Roll or delete any token made for the Mac or for a connector.
- In each other connected service, log out of its other sessions.

How to tell it worked: claude.ai lists no connected connector; the Cloudflare token list shows none from the lost Mac.

### 9. Replace the Mac's own keys (S15, S16, S17)

Why: these keys live only on the Mac. Some reach other services.

- **The usage receiver's key (S15).** Nothing to revoke at a service: it works only on the lost Mac itself. The replacement Mac makes its own when its receiver first runs.
- **Each project's development keys (S16).** For each project, open its `.env.example` in the repo: it names each key. Roll each one at its provider (make a new key, delete the old). Save the new keys only in the secrets folder of your trusted Mac, `~/.zeroe-agentic/secrets/<repo>/.env`, never in a repo.
- **Ledger notifier webhooks (S17), if any are on.** In Slack or Google Chat, delete the webhook and make a new one.

How to tell it worked: each provider lists only the new key; the project's `scripts/setup.sh` runs on the trusted Mac with the new keys.

### 10. Remove the Mac from Tailscale, once used (S18)

Why: Tailscale is a private network between the two Macs. It is not in use until the second Mac.

- Go to `https://login.tailscale.com/admin/machines`. Find the lost Mac and remove it.

How to tell it worked: the lost Mac is gone from the list of machines.

### 11. Lock or erase the Mac with Find My (S19, S20, S21)

Why: this protects what is still on the disk, and the keychain with it.

- Go to `https://www.icloud.com/find` and sign in with the Apple account.
- Pick the Mac. Choose **Lock** if you may get it back. Choose **Erase** if you will not.
- Change the Apple account's password, and remove the Mac from the account's trusted devices.
- The FileVault recovery key (S20) is not revoked: once the Mac is erased, it opens nothing.

How to tell it worked: Find My shows the lock or erase as pending or done. Both run the next time the Mac goes online.

### 12. Afterwards

- Tell the coordinator, so it writes the event in the run's notes and stops any task that was on the lost Mac.
- Set up the replacement Mac with `/setup-mac`. It signs everything in again, with new keys.
- Fix the secrets list where a "to confirm" point turned out different.

## What makes a Mac safe before it is lost

`/setup-mac` checks three macOS settings on every run (`skills/setup-mac/SKILL.md`, stop 2). They make a Mac safe at rest, when it is shut or locked:
- **FileVault** on: the disk stays locked until someone types the password.
- **Screen lock**: the screen locks and asks for the password straight away.
- **Find My Mac** on: needed for step 11.

If any is off, `/setup-mac` stops and asks you to turn it on. Run `/setup-mac check` to see all three at any time.

## Dry run

Practice once, so the pages are familiar on a bad day. **Revoke nothing.** Open each page, check it shows what the step says, and tick it.

| Step | Open this page | Revoke nothing, just check | Done |
|---|---|---|---|
| 1 | Orca Mobile on the phone, and Orca's account settings | You can find where the pairing and the sessions are listed (note where, for O1) | [ ] |
| 2 | claude.ai Settings, Account, as the home account | You can find "sign out of every session" (note its label, for O3) | [ ] |
| 3 | The same page, as the worker account | The same | [ ] |
| 4 | The OpenAI account's security settings | You can find "log out of all devices" (note the page, for O8) | [ ] |
| 5 | `https://github.com/settings/applications` and `https://github.com/settings/tokens` | "GitHub CLI" is listed; note any token you do not recognise | [ ] |
| 6 | `https://github.com/settings/sessions`, `https://github.com/settings/keys`, `https://github.com/settings/security-log` | Each session is one you know; note any SSH key (for O5) | [ ] |
| 7 | claude.ai Settings, Connectors; `https://id.atlassian.com/manage-profile/apps`; `https://id.atlassian.com/manage-profile/security` | Atlassian is connected; Claude is in Atlassian's app list | [ ] |
| 8 | claude.ai Settings, Connectors; `https://dash.cloudflare.com/profile/api-tokens` | Note every connector listed (for O6) and any Cloudflare token | [ ] |
| 9 | Each project's `.env.example`, and each key's provider | You know where each key would be rolled | [ ] |
| 10 | `https://login.tailscale.com/admin/machines` (once Tailscale is used) | The Mac is listed | [ ] |
| 11 | `https://www.icloud.com/find` | The Mac is listed and shows its place; do not press Lock or Erase | [ ] |

When every row is ticked, tell the coordinator, with any "note" answers, so the secrets list’s verification checks get fixed. The dry run is part of the acceptance test (decision 108).
