---
name: usage-report
argument-hint: "month <YYYY-MM> | by-task | project <name> | by-role | short"
description: Show what each project costs in agent time and tokens, per month and per task, with a list-price estimate in dollars. Use when the person asks "how much did this project cost", "how many tokens did that task use" or "what did the agents cost us this month", asks how much time or how many tokens a project or task used, what a project's agent work costs, or types /usage-report. Not for checking the Claude plan's own limits.
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `month <YYYY-MM>` | Cost per project for that month. |
| `by-task` | Cost per task. |
| `project <name>` | Only that project. |
| `by-role` | Where the plan's usage goes inside the loop. |
| `short` | Same result, tables only, no teaching. |

This skill shows how much agent time and how many tokens each project used, so the person can see what the work costs (decision 26). It prints the numbers as a table, from supported sources only.

# Where the numbers come from

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/usage-report/SKILL.md`).

- **Codex.** The report reads local rollout headers and cumulative token counts in the selected Codex home. Show its separate project and month totals, with Ledger branches for task mode. Active time, cost and role are unavailable. Skip Claude receiver instructions and by-role commands on Codex-only machines.
- **The session register.** The zeroe-agentic plugin's session-register hook writes a line to `~/.zeroe-agentic/sessions.jsonl` when each session starts and when it ends. Both lines name the project (`owner/name`, from the repo's git remote), the client the project is for (from a `Client:` line in the project's `CLAUDE.md`) and the git branch. The end line also names the Mac. The report uses the end line when there is one. A session that never ended, such as one a crash cut off, still has its start line.
- **Claude Code's own usage numbers.** Claude Code can report its numbers through OpenTelemetry, a standard way for programs to send measurements. A small receiver on this Mac, `2026-12-06-usage-receiver.py`, saves them in `~/.zeroe-agentic/usage/`. The report uses three: active time, tokens, and Claude Code's cost estimate.

The report joins the two by session id.

Only active time counts: the time Claude Code was working. Time waiting at a prompt, or for a person, is not counted. A person's own typing time is left out too.

The dollar figure is an **estimate** at list price, not money spent. On a subscription, use inside the plan is not metered in dollars. Hours and tokens are the measured numbers; the estimate is a reference.

# What the receiver keeps

The receiver trims each batch to what the report uses before it saves it. It keeps:
- three metrics: `claude_code.active_time.total`, `claude_code.token.usage` and `claude_code.cost.usage`;
- on each data point, its times and its value;
- these attributes only: `session.id`, `type`, `model`, `query_source`, `speed`, `effort`, `agent.name`, `skill.name`, `vcs.owner.name` and `vcs.repository.name`.

Everything else Claude Code attaches is dropped and never written. That includes `user.email`, the account ids and `organization.id`. The files are readable by the Mac's owner only.

The receiver listens on this Mac only, at `http://127.0.0.1:4318`. It takes a batch only with a shared key: a long random password that Claude Code sends with each batch. The key lives in two places on the Mac, and nowhere else:
1. the file `~/.zeroe-agentic/usage/receiver-key`, readable by the Mac's owner only. The receiver makes it on its first run;
2. Claude Code's setting `OTEL_EXPORTER_OTLP_HEADERS`, in the `env` block of `~/.claude/settings.json`, set at switch-on (step 2).

If the key in the file changes, the setting must change with it. Never print, copy or quote the key.

The receiver handles at most 8 connections at once, so one caller cannot pile up work on it. A connection beyond that gets a 503, the web's "busy, try again" answer. The trade-off: a program on this Mac can hold all 8 open, and batches then get a 503 until it lets go.

# Steps

1. Run the report, changing nothing:
   `python3 -I "${KIT}/skills/usage-report/2026-12-06-usage-report.py"`

   Add what the person asked for:
   - `--project owner/name` for one project. It counts that owner's sessions only. Sessions whose owner is not known (`?/name`, see below) are never in its row or its Total. If some share the name, a line above the table says how many.
   - `--project name`, without an owner, matches that name under every owner, and `?/name` too. If more than one matches, a line above the table says so and each gets its own rows. The Total then adds them together, so use `owner/name` for one project's cost.
   A session's owner is not known when its folder is gone and nothing on record names its git remote. It shows as `?/name`, after the folder's name, on its own row. It is never counted under a known owner, even when only one known project has that name: one owner's hours must never show on another owner's row.
   - `--month YYYY-MM` for one month (months are in UTC);
   - `--by-task` for a row per task: the Orca task a worker ran, or the Ledger session its `session-NN-<item>-<slug>` branch names.
If the person already saved what the script printed, read that instead of running it again.
2. If it says there are no numbers, say so plainly. The usual reason is that telemetry is not switched on or the receiver is not running on this Mac. Switching them on is a machine setting: it is the coordinator's step after the owner agrees, never this skill's. `/setup-mac`'s "Usage telemetry" step does all of it (`--apply telemetry`): it makes the key file, merges the settings below into each Claude account's user `settings.json` (with a backup), and installs and loads the receiver's launch agent. What it sets:
   - The address is exactly `http://127.0.0.1:4318` (the metrics endpoint `http://127.0.0.1:4318/v1/metrics`). Not `localhost` and not another port: `localhost` can reach a different program listening on the Mac's other loopback address, and the numbers would go there.
   - The key goes in Claude Code's setting `OTEL_EXPORTER_OTLP_HEADERS`, in the `env` block of `~/.claude/settings.json` on that Mac. Its value is `Authorization=Bearer ` (with the space) followed by the contents of `~/.zeroe-agentic/usage/receiver-key`. Not in a repo's `.claude/settings.json`: Claude Code ignores this setting there. Each Mac has its own key.
   - If the receiver says `receiver-key` was empty and it wrote a new key, the setting needs the new key. If it says the key is too short, it stops; its message says what to do.
3. Report to the person:
   - the table, as printed;
   - every line above and under the table: they say when the numbers need care;
   - that "Est. $" is an estimate at list price, not money spent;
   - that hours are active time only.
   Copy numbers exactly. Never round them again or add them up yourself: the table has a Total row.

# Typical hours and tokens per size (G4)

`task-breakdown` gives each task a size, S, M or L, in its queue file's `size:` line. Once ten tasks of a size have run, the report prints that size's typical (median) active hours and tokens per task, beside the count it rests on, so a new spec's tasks can be estimated from their sizes. Below ten tasks of a size it prints "not enough tasks yet" for that size, never a number.

Run it with `--sizes` (on its own or with `--by-task` or `--project`). It prints a "Typical hours and tokens per task size" section under the table, reading, read only, each run folder's `queue/started/` task files and each run's `docs/tasks/`. A session is matched to its task file by branch first (the worker the run started from that file, the file's `branch:` line, or the `<item>/<slug>` that a `session-NN-<item>-<slug>` branch names), then by its Orca task title. Only finished tasks count: a run's state records the pull request as merged. A task's figures are all its sessions in every month; `--month` narrows the table only. The lines under the section count the tasks with no size line, the ones that match no task file, and the ones not merged yet; they are in no size's figures.

Report the section as printed, with the lines under it, and say the figures are typical (median) figures, not a promise. Copy the numbers exactly. Never work a typical figure out by hand from the per-task rows, and where the section says "not enough tasks yet", give no number for that size.

# Lines above and under the table

- **More than one project is named ...**: a bare `--project` name matched several owners. Each is on its own row.
- **Sessions under ?/name have no known owner, and owner/name has the same name ...**: they are on their own `?/name` row, not counted under the known project. Do not add them to it.
- **N session(s) under ?/name have no known owner, so they are not in owner/name's row or its Total ...**: with `--project owner/name`. Run `--project name` without the owner, or no `--project`, to see them.
- **Orca's records could not be read**: with `--by-task`, Orca's tasks are not named. Those sessions show under their Ledger branch or as "(no task named)".
- **Warning: ... tokens but no active time**: Claude Code may have sent active time without its `type` attribute, so hours may be missing.
- **Skipped N bad ...**: some saved numbers were missing, negative, not finite or the wrong shape. They were left out.

# Run it within 30 days of the month's end

`/restore-sessions` keeps only the last 30 days of the register when it tidies it. After that, older sessions lose their project and client, and the report falls back to the repo's remote or the folder name. So run the monthly report within 30 days of the month's end, and keep what it printed.

# Backfill, for testing only

`--backfill-from-logs` reads the session logs in `~/.claude/projects/` once. Their format is internal to Claude Code and changes between versions, and they are deleted after 30 days. So its output is marked "UNSUPPORTED, FOR TESTING THE REPORT'S SHAPE ONLY". Use it only when asked to test the report's shape. Whenever you show its numbers, say they are unsupported and are not a project's real usage or cost. A log line it cannot read is skipped and counted under the table.

# Usage by role

`2026-12-11-usage-by-role.py` shows where the plan's usage goes inside the loop: weighted usage by role (coordinator, worker build, worker fix round, review run, helper, temp folder, other projects), by account, by model and effort, by this repo's task and per merged pull request, with the share spent on fix rounds and on reviews that ran again, each session's largest and average context, and the share of input that was a cache read.

- **What it reads**: only counts and labels. From session logs: type, timestamp, requestId, uuid, cwd, gitBranch, entrypoint, effort, the model and the four token counts. From a run folder: `state.json` (main checkout, workers' worktrees, branches, parents and pull requests) and, in each review folder `reviews/<pr-N-time>/`, every `claude-<reviewer>.json` the kit's review runner writes, one per reviewer (its usage, turns and model names). Each file is one reviewer run and the folder is the pull request's review run; `.err` files are not read. A review folder with no `claude-<reviewer>.json` is listed under "Review folders skipped", with a count, never counted as zero.
- **Roles**: the coordinator's own subagents, such as Confluence syncs, show as "helper". A worker's subagents stay under its role, as "worker build > subagents" or "worker fix round > subagents".
- **What it never uses**: the text of any message, prompt or review result. Each log line is parsed whole, but its text is never kept or printed. Every path comes from the caller; it has no default folder and opens nothing outside the folders it is given.
- **What it prints**: counts only. Every project outside the loop is one line, "other projects (hands-on)", never named. Account shows as "unknown": no field it reads tells the two accounts apart. Weighted usage (input x1, cache write x1.25, cache read x0.1, output x5) is a relative measure, not the plan's limit.
- **Who runs it**: the coordinator, on the real logs. Workers never read `~/.claude`; its test runs on made-up logs only.

```
python3 -I "${KIT}/skills/usage-report/2026-12-11-usage-by-role.py" --projects ~/.claude/projects \
  --run-dir <the run's folder> --since <ISO date> --until <ISO date> [--format md|json]
python3 -I "${KIT}/skills/usage-report/2026-12-11-usage-by-role.py" --projects ~/.claude/projects \
  --run-dir <the run's folder> --weekly-line > <file>      # then: needs-you summary --usage-line <file>
```

The coordinate skill's step i runs the `--weekly-line` form for the morning summary, for a run of the kit's own repo (KIT-29).

Pass only this repo's runs to `--run-dir`: every pull request in a run's `state.json` is counted as this repo's task, so another project's run would show under the wrong name. When a stand-in run reviewed some of the pull requests, add its review folders with `--reviews <stand-in run>/reviews` (repeatable). They count under the first `--run-dir`. A review folder reached through both counts once.

`--weekly-line` prints one line: the last 7 days against the 7 before, with total weighted usage, the top three roles and weighted usage per merged pull request, each with its change.

# Rules

- Never read or quote a session's conversation. The report prints numbers, project and client names, months and task titles, nothing else.
- Never switch telemetry on, change `~/.claude` or start the receiver yourself. Those are machine settings.
- Never read, print or copy the receiver's key.
- A client's numbers go only to the person who asked. Do not paste them into another client's repo, ticket or chat.
