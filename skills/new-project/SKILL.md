---
name: new-project
description: Make a brand-new repo for a project, set up for the agents from the kit's starter template. Use when someone says "make me a new repo for this app", "create the GitHub repo for the new project" or "set up a fresh repo for the loop". It comes with main and prod (decision 23), the pre-push guard, the Zeroe Ledger and the same setup check as /adopt-repo. It narrates every step as a table and stops only where the person has a step to do, such as saying yes to creating the GitHub repo or pushing main and prod. Use when someone types /new-project or asks to start, create or set up a new project repo for the loop. Not for a repo that already exists, which is /adopt-repo, and not for scoping what to build, which is /discovery.
argument-hint: "<repo name> | short"
---
# /new-project

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/new-project/SKILL.md`).

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `<repo name>` | Start a new project repo with that name. |
| `short` | Same result, tables only, no teaching. |

This makes a new project repo that the loop can work on from its first task. It copies the kit's starter template, gets `main` and `prod` onto GitHub, switches on the guard, sets up the Ledger, then runs the same setup check as `/adopt-repo` (decision 33).

Two words used here:
- **`main`**: the branch where work is merged and checked, but not live.
- **`prod`**: the branch that goes live. Workers and coordinators may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy.

`short` (decision 88): the same steps and the same stops, tables only, no teaching text.

## How it talks (decision 91)

Before setup, say in the first row, “Codex asks once per new folder whether you trust it. A separate Claude worker account needs its own first approval in the main project folder. Check the account and path. Move from **No, exit** to **Yes, I trust this folder** before pressing **Enter**. Only you can approve.” In the loop route every owner action through the orchestrator's item, once.

Every step is one table row:

| Step | What I found | What I'll do and why | What you need to do |
|---|---|---|---|

It stops only where the person has a step to do: saying yes to the GitHub repo, pushing `main` and `prod`, saying yes to its rounds automation, a sign-in. Everything else just runs. It ends with a summary table.

## The order (decision 37)

Direct pushes to `main` are allowed. During setup the person creates both branches together, before the pre-push hook starts protecting `prod`.

### Step 1: ask, then check

Use the supplied repo name, `gh api user --jq .login` for the default owner and the current project folder if empty. Ask only for missing choices such as a different organisation or whether this is client work. Show the private default in the creation confirmation. Use the profile's loop mode or `fast` unless requested otherwise (`thorough` keeps the full Ledger). Both use green CI and merge-check.

For this run, set `MODE` and use the [full `round-state.py init` command in step 5](../../docs/2026-12-06-agentic-loop.md#set-up-the-project-run-and-chat). To set the default for every new run, use `loop.mode` in the person's profile. Then run these read-only checks.

| Check | Command |
|---|---|
| Signed in to GitHub | `gh auth status` |
| The name is free | `gh repo view <owner>/<name>`: an error "Could not resolve" means free. If it is taken, ask for another name. |
| The template is there | `ls "${KIT}/templates/project"` |

If the person is not signed in, stop: signing in is theirs (`gh auth login`).

### Step 2: copy the template

Make a new, empty folder next to the person's other projects (ask where if unsure; refuse a folder that already has files). Copy the template as it is in the installed kit, so later template changes come along by themselves:

```sh
cp -R "${KIT}/templates/project/." <new folder>/
git -C <new folder> init -b main
```

Fill in what the person told you in the `Project` blanks at the top of `CLAUDE.md`; leave a blank you do not know as it is. Commit the files with explicit paths (`git add` each top-level item, never `git add -A`): `Start <name> from the Zeroe starter template`.

### Step 3: create the GitHub repo, only after a yes

Creating a GitHub repo is outward-facing: it makes something under the person's account. Show the exact line and wait for a yes:

```sh
gh repo create <owner>/<name> --private
```

Ask once, on the item in the loop, "Create the private GitHub repo `<owner>/<name>`?" Run it only on a yes. Then add the remote: `git -C <new folder> remote add origin https://github.com/<owner>/<name>.git`.

### Step 4: the person pushes main, then prod

Give the person these two lines to run in their own terminal, in the new folder, in this order, and wait until they say done:

```sh
git push -u origin main
git push origin main:prod
```

The second makes `prod` from the first commit on `main`. Only the owner creates `prod`. Check they landed with `git -C <new folder> ls-remote --heads origin` (read-only); both `refs/heads/main` and `refs/heads/prod` must be there.

### Step 5: enable the Git pre-push hook

Only now that `prod` exists:

```sh
git -C <new folder> config core.hooksPath hooks
```

From here the hook refuses `prod` only. Prefer pull requests into `main` because CI runs there.

### Step 6: the Ledger and the setup check

1. Make a branch, `setup-ledger`. Run `/zeroe-ledger bootstrap` there, before any discovery, so every session from the first one has a brief and a close-out (decision 54). It writes `"mirror": { "adapter": "none" }`: the Ledger's Confluence copy stays off (decision 82).
2. Run the setup check, the same one `/adopt-repo` uses (read-only):
   ```sh
   python3 -I "${KIT}/skills/adopt-repo/2026-12-12-repo-setup-check.py" check <new folder> --remote
   ```
   Expect no missing pieces or planned writes. Starter files show `differs` because Ledger appended "Where are we?" to `README.md`. If it plans a write (for example the `Design system:` line in a project with screens), follow `/adopt-repo`'s Step 3 for that write. The person's approval for their new project covers it. Report any production hold and investigate it because the template deploys only from `prod`.
3. Commit with explicit paths, push the `setup-ledger` branch and open the pull request with `gh pr create`. The coordinator merges it after green CI and merge-check.

### Step 7: the project's own run and chat

With a separate Claude worker account, once the project chat and checkout are verified and before the first worker pick, follow [Claude worker account setup](../adopt-repo/SKILL.md#claude-worker-account-setup). Run `read-screen` first. If trust is missing, use `start-terminal --agent claude --account` there to open the verified main checkout on that worker account.

Use [Set up the project run and chat](../../docs/2026-12-06-agentic-loop.md#set-up-the-project-run-and-chat) with the full GitHub name, absolute main checkout, loop mode and signed-in GitHub login. Create no bot. Reuse the project's run and one orchestrator chat. Verify State `project-chat`, the bound Codex or Claude coordinator and the Ledger setup pull request after green CI and merge-check before the first task.

### Step 8: Confluence pages, if the person wants them

Skip unless requested and connected. Record the requested pages for status-sync in the profile only with consent.

## The summary

End with one table:

| Step | Done | Where | Still yours |
|---|---|---|---|

with a row each for the folder, the GitHub repo, `main`, `prod`, the pre-push hook, the Ledger pull request, the run, coordinator and orchestrator chat, the rounds automation (on, or off and why) and Confluence. Run the first agreed small task through the orchestrator and show the pull request and its checks. The template has npm checks in `scripts/check.sh`. Adapt those only when the stack differs.
