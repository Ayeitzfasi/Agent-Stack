# Coordinate: setting up a run, a second run, and switching the rounds on

A reference file of the coordinate skill (`SKILL.md` beside it), read only when a run is set up or its automation is switched on. It is not a skill. `<plugin root>` and the rule on writing every command out in full are as `SKILL.md`'s "The tools" says.

# Setting up a run the first time: /coordinate init

A person, or the coordinator chat, runs this once per run:

```sh
python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py init <run id> --repo <owner/name> --repo-path <path of the repo's main checkout> --max-workers 3 --branch-style orca --github-user <GitHub name>
```

- Use `--branch-style orca` unless the main checkout contains `.ledger/ledger.json`. With that file use `--branch-style ledger` (decisions 28, 34 and 71). Then each queue file must name its branch: `<item>/<slug>`, for example `KIT-26/one-ledger`, which step g reserves as `session-NN-<item>-<slug>` before it makes the workspace, or a `session-NN-<item>-<slug>` branch reserved before.
- For `--max-workers` use the [project setup limit](../../docs/2026-12-06-agentic-loop.md#set-up-the-project-run-and-chat).
- init refuses, and changes nothing, if the run already has state. It warns when another run already records the same repo. Change settings by editing `state.json` only while no round holds the lock.

Then put each ready task in `queue/` as its own file, named so they sort in order (`001-name.md`, `002-name.md`). Before writing one, read the follow-ups list ("Planning the next task" in `2026-12-12-coordinator-session.md`). Each file starts with a short header, then the whole spec the worker gets:

````text
---
title: Setup: add the needs-you list
files: skills/needs-you/, evals/needs-you/, skills/coordinate/SKILL.md
depends_on: https://github.com/<owner/name>/pull/57
branch: (optional; in a Ledger repo required, as <item>/<slug>, for example KIT-26/one-ledger)
---
<the task spec>

Check it yourself:
```sh
grep -q 'needs-you' skills/coordinate/SKILL.md
```
````

Keep `Check it yourself:` on its own line immediately followed by one fenced shell block. Replace the example with a command that verifies the change, even for a docs task. State `ready` cannot run prose.

- `files:` lists every file or folder the task may touch. A task with no `files:` line never starts, because the round cannot tell whether it clashes with another. Each file must already be in the repo's `origin/main`, unless it is marked `(new)` (a file the task makes) or written as a folder with a trailing `/`. Otherwise `ready` holds the task and its log line names the file (G81). `ready` reads the main checkout's `origin/main` and does not fetch, so a file merged since the last fetch holds the task until the checkout is fetched.
- For PRD task files add `parallel: yes` to each independent feature that can start alongside the others. Omit it for prerequisites and dependent work. Direct queue entries already use file holds and dependencies.
- `depends_on:` (optional) lists pull request URLs, separated by commas, that must be merged before the task starts. `ready` holds the task until each one is, and its log line names the ones it waits for and their state (G46).

# One run per project

Each project has its own Orca run, its own state folder and its own `/coordinate` (decision 52). A run records one repo, and its rounds act only on that repo's pull requests: `check-url`, the state helper and every script refuse any other repo's URL for that run. A task for another project goes in that project's run, never beside it. `merge-check.sh` looks across every run in the state folder for the one that records a pull request's repo, and names it.

For a new or adopted project follow [project setup](../../docs/2026-12-06-agentic-loop.md#set-up-the-project-run-and-chat). Never create its run from a session already bound to another project. Keep live tasks in their original run until clean-up. Use the project's saved chat for wake-ups and results.

# How to switch it on

This alternative is for existing standalone Claude Code automations. For orchestrator wake-ups follow project setup instead. Never schedule both for the same run.

The coordinator does this only after the owner says yes. Never run it from a round.

1. **The rules line in `CLAUDE.md`, first.** The automation starts each round in the repo's main checkout, so the round reads that repo's `CLAUDE.md`. This repo's `CLAUDE.md` says every session starts with "Start of every session" and waits for the owner's go-ahead after each step. A round would stop at the first step and hold its lock. So `CLAUDE.md` needs a line, beside the Workers section, that names `/coordinate` rounds as unattended, like workers: a session whose first prompt is `/coordinate <run id>` skips "Start of every session", does not explain and wait, follows the coordinate skill, and stops only where the skill says stop. That is a rules change, so it goes through its own pull request, and the coordinator merges it after green CI and merge-check (decision 115); the automation stays off until it has merged. This repo's `CLAUDE.md` already has the line. Do the same in any other repo the automation would start in.
2. Set up the run's state with `/coordinate init` and fill the queue. Check `settings.workspaces_root` in `state.json`: it must be the folder Orca makes workspaces in (on these Macs, `~/orca/workspaces`). `run-checks` refuses a workspace outside it.
3. Use the plugin root of the loaded skill. Check the existing schedule with `orca automations show <id>`.
4. Use the standalone schedule only where the owner's existing Orca Claude Arguments include `--dangerously-skip-permissions` with hooks active. Otherwise use the bound coordinator. Leave host settings to the owner. The schedule starts a fresh Claude session in the repo's main checkout every 20 minutes, but only when the precheck finds work.

**Existing tool lists.** The following describes older standalone profiles only. Use decision 117 for all new starts.

The list allows only:
- this skill's scripts, the watcher and needs-you, each by its full path;
- the Orca and GitHub commands the steps name, each by its first words (`gh pr merge`, `orca worktree rm` and so on);
- no `gh pr comment`. A round merges from green checks and merge-check alone. Use step d.3 for green CI and log skipped checks by name.
- no `git` at all: the one git step, clean-up, runs through `cleanup-check.sh`, which runs four fixed read-only git commands, and the state helper's `delete-branch`, which runs no git: it deletes through one fixed `gh api -X DELETE` on the run's repo, for a branch GitHub says is merged into `main` at its current head, never `main`, `prod` or the default branch. `ready` reads `origin/main` with `git cat-file` inside the state helper too. The trial merge runs git only through `safe_git`, in its own clone under the state folder: it reads the main checkout once to clone it, fetches from GitHub by the run's repo name, and never pushes. A rule like `git -C:*` would also allow `git -C . -c alias.x='!<any command>' x`;
- Write and Edit only in this run's `rounds/` and `outbox/` folders and its `decisions.md`. No Write rule for `queue/`: step g's queue files, `queue/prd-*.md` and `queue/task-*.md`, are written by the state helper's `queue-prd` and `queue-task`, which check the path rule and never overwrite a file, so a round cannot go round them (KIT-106). `state.json` and `specs/` change only through the state helper, and `reviews/` only through review-pr, so a round cannot write a `comment.md`. (In a rule, a path that starts with `~/` starts from the home folder.)

- no `orca terminal create`, which would run any command it is given: a connected Codex start uses `worker-start --worktree "path:<workspace>" --agent codex`. The sandbox fallback uses the hand-off script’s `start` form. The hand-off script is the one other script that writes with git: it commits a Codex worker's checked change and pushes it to that worker's own branch only, never to `main` or `prod` and never forced.

So the list fails closed: a command that a message or a diff tricked the round into running is refused, not run, unless it is one of the commands above.

A normal round reads CI from GitHub. The sandboxed Codex fallback runs task checks inside its sandbox before opening a pull request.

It leaves out `orca orchestration check`. It allows `run-use` in one form only, `Bash(orca orchestration run-use --id <run id>)` with this run's id and nothing after it: the round's bind in step a (KIT-135). The list matches commands as written, which is why a round writes each path in full.

```sh
R='<run id>'
orca automations create --name "Coordinate $R" \
  --trigger "*/20 * * * *" \
  --provider claude --workspace "path:<repo main checkout>" --fresh-session \
  --extra-agent-args="--model claude-opus-5-5 --effort high" \
  --precheck "bash '<plugin root>/skills/coordinate/2026-12-06-precheck.sh' $R" \
  --precheck-timeout 120 \
  --prompt "/coordinate $R"
```

Replace the plugin root and run id before use. Orca limits extra arguments. The host supplies the launch flag.

5. Keep the bound coordinator listening for worker reports. On a report it immediately takes the round lock and handles new mail through the same cursor as the automation (steps a–d). Only the lock holder acts. The scheduled round catches missed reports, pending checks and follow-ups. Never start a second consumer on a held lock.
6. Check it: `orca automations list`, then `orca automations runs --id <automation id>` after the next 20 minutes. A run marked `skipped_precheck` means there was nothing to do. Read the newest round log in the state folder.

To stop it: `orca automations edit <automation id> --disabled`.

### Reference for existing standalone Claude profiles

Compare existing standalone tool settings to this legacy list. `P` denotes the plugin root, `R` the run. This is a reference, not an Orca command. Leave settings and permissions with the owner.

```text
Read Grep Glob Skill 'Write(~/.zeroe-agentic/coordinator/$R/rounds/**)' 'Edit(~/.zeroe-agentic/coordinator/$R/rounds/**)' 'Write(~/.zeroe-agentic/coordinator/$R/outbox/**)' 'Edit(~/.zeroe-agentic/coordinator/$R/outbox/**)' 'Write(~/.zeroe-agentic/coordinator/$R/decisions.md)' 'Edit(~/.zeroe-agentic/coordinator/$R/decisions.md)'
'Bash(python3 -I $P/skills/coordinate/2026-12-06-round-state.py:*)'
'Bash($P/skills/coordinate/2026-12-06-review-pr.sh:*)'
'Bash($P/skills/coordinate/2026-12-06-post-review.sh:*)'
'Bash($P/skills/coordinate/2026-12-06-run-checks.sh:*)'
'Bash($P/skills/coordinate/2026-12-08-trial-merge.sh:*)'
'Bash($P/skills/coordinate/2026-12-06-merge-check.sh:*)'
'Bash($P/skills/coordinate/2026-12-06-cleanup-check.sh:*)'
'Bash($P/skills/watch-workers/2026-12-06-watch-workers.sh:*)'
'Bash(python3 -I $P/skills/needs-you/2026-12-06-needs-you.py:*)'
'Bash(python3 -I $P/skills/restore-sessions/2026-12-06-restore-sessions.py --json)'
'Bash(python3 -I $P/skills/usage-report/2026-12-11-usage-by-role.py:*)'
'Bash(python3 -I $P/skills/coordinate/2026-12-08-usage.py:*)'
'Bash($P/skills/coordinate/2026-12-08-codex-control.sh:*)'
'Bash($P/skills/coordinate/2026-12-11-codex-handoff.sh:*)'
'Bash(orca orchestration run-current --json)'
'Bash(orca orchestration run-show --id $R)'
'Bash(orca orchestration run-use --id $R)'
'Bash(orca orchestration worker-read:*)'
'Bash(orca orchestration inbox:*)'
'Bash(orca orchestration brief:*)'
'Bash(orca orchestration reply:*)'
'Bash(orca orchestration send:*)'
'Bash(orca orchestration task-create:*)'
'Bash(orca orchestration worker-start:*)'
'Bash(orca orchestration worker-show:*)'
'Bash(orca orchestration worker-list:*)'
'Bash(orca orchestration worker-release:*)'
'Bash(orca orchestration worker-stop:*)'
'Bash(orca orchestration approve:*)'
'Bash(orca orchestration deny:*)'
'Bash(orca worktree create:*)'
'Bash(orca worktree list:*)'
'Bash(orca worktree rm:*)'
'Bash(gh pr view:*)'
'Bash(gh pr list:*)'
'Bash(gh pr checks:*)'
'Bash(gh pr merge:*)'
'Bash(date:*)'
'Bash(ls:*)'
```
