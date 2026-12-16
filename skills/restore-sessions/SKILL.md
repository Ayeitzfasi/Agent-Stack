---
name: restore-sessions
argument-hint: "plan | open | short"
description: Bring back the Codex or Claude Code sessions a restart, crash or flat battery cut off, each in an Orca tab in its own folder, coordinator first. Use when the person says "my sessions didn't come back after the restart", "the Mac restarted and my tabs are gone" or "get my agents back", or says the Mac restarted, their sessions are gone or did not come back, asks to restore or resume their sessions, or types /restore-sessions. Not for opening one session by hand.
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `plan` | List the cut-off sessions and open nothing. |
| `open` | Reopen them, each in an Orca tab in its own folder. |
| `short` | Same result, tables only, no teaching. |

Only the kit's own coordinator runs the list-only form (`--json`, never `--open`) each round. The plan covers every session on the Mac, so a project's run never reads it. Record the returned `item` key and title once in the local needs-you list (KIT-29). A new interruption gets a new key (KIT-100). Only the orchestrator notifies the owner on the matching Orca item. Keep the plan and folder names local. Only a person starts the restore.

Run this after the Mac comes back. The person opens Orca, opens one terminal in a project that holds no client work (this kit's own repo, for example), runs `codex --dangerously-bypass-approvals-and-sandbox` or `claude --dangerously-skip-permissions`, and asks for it. The launcher's own session log keeps the plan's folder names, so it should not sit in one client's repo. It just runs (decision 24): show the result afterwards, not a plan to approve first.

# One project after a restart

Use the verified incumbent’s Home. Keep results private. From the agreed main checkout set `KIT` to the installed kit root and use the saved run ID, full owner/repository, bot name, local bot ID and Home chat ID. Follow [Home rounds](../coordinate/2026-12-17-home-chat.md) for authority and registration. Never forward a session handle or register again to recover.

1. Confirm the current owner Home (`self=true`) with `orca bot chats --environment local --json`. Check the saved project ID and generation against GitHub and Orca. A null coordinator handle proves no vacancy. The helper uses the same verifier as Home heartbeat before and after reading the inventory. It requires the current chat’s own binding and reads only local Orca records for that route. It also checks other saved routes for conflicts.
2. Run the read-only inventory. It follows item and worker cursors and holds on partial results or inconsistent identities. Keep all output on this Mac.

```sh
python3 -I "$KIT/skills/restore-sessions/2026-12-17-recover-run.py" --run "$RUN" --repo "$REPO" --coordinator "orca_session_id:$HOME_CHAT" --bot "$BOT" --bot-id "$BOT_ID" --chat "$HOME_CHAT"
```

3. Compare each linked dispatch with its task, session, worktree and branch. Keep `paused_workers` on their planned items even if the state says running. Keep `deferred` failed attempts and their saved worktrees separate. Never infer a restart from `uncertain`, an unlinked item or missing activity. Honor all holds. This inventory never binds, launches, resumes, edits state or consumes mail. Only the verified incumbent continues through coordinate's normal mail handling.

Run registration lives in State and Orca independently of SessionStart and SessionEnd. The Home bind records the project and generation. Home start saves intent before launch and records the verified receipt. For a pending start hold the queue and reconcile the original receipt through Home record. Never replay a launch. For cleanup follow Home rounds step f after confirming release and a fresh binding. The cleanup check compares the recorded linked worktree and clean branch with the merged PR head. Preserve work on any doubt. Inventory alone never permits removal.

Without session hooks, Codex loses automatic start and end records, interruption detection from those records and injected startup guidance. Written rules still require an agent to load them. Existing or custom bot profiles need a separate parity check. Without Stop there is no end-of-turn duplicate warning. Run the local check and verify the CI scan on the actual head. An approval proves none of these events ran.

For a legacy shared orchestrator route only, omit both bot flags and pass the independently verified project chat as `--chat`. It must match the saved `project_chat`. Never fall back to that route after a Home mismatch. Use the personal restore below separately.

# How it knows what was running

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/restore-sessions/SKILL.md`).

Codex uses the first `session_meta` record in the selected Codex home's sessions folder. Without register evidence of interruption, show eligible personal sessions for manual `codex --dangerously-bypass-approvals-and-sandbox resume <id>` only. Without local data, say “Codex session history unavailable” and continue. For a restored Codex coordinator verify the run binding before resuming work.

The zeroe-agentic plugin's session-register hook writes one line to `~/.zeroe-agentic/sessions.jsonl` when a session starts and one when it ends. A session that started and never ended was cut off. A normal shutdown or restart is different: Claude Code logs an end for every open session just before the Mac goes down. So an end with reason `other` (or none) logged in the five minutes before this boot also counts as cut off; a person's own `/exit` does not. A tab or terminal the person closed in those five minutes may also log `other`, so it may come back too. The script reads the boot time from `/usr/sbin/sysctl -n kern.boottime`. If it cannot, it treats every end as a close and says so in the plan. On a Mac with no register yet, the script falls back to the newest session in each Orca folder used in the last day, passing over `claude -p` runs.

It works out who each session was from Orca's records: a run's coordinator, a task's worker, or the person's own session. A session inside an Orca workspace that matches no task is treated as a worker, so it is listed, never reopened.

# Steps

1. See the plan first, changing nothing:
   `python3 -I "${KIT}/skills/restore-sessions/2026-12-06-restore-sessions.py"`

2. If the plan lists folders under "Not an Orca project yet", ask the person once, naming them: "Add these to Orca so their sessions can come back?" For a yes, run the script with `--add-to-orca` and the numbers the plan gave, or `all`, for example `--add-to-orca 1 3`. Never type a folder name into a command yourself: a folder's name can hold characters a shell would run. Never add a folder without a yes. Then run step 1 again.
3. Open the sessions:
   `python3 -I "${KIT}/skills/restore-sessions/2026-12-06-restore-sessions.py" --open`
   Restores use full access even if the old session used another mode. Keep hooks active. Once the new tab settles, read it with `orca terminal read --terminal <handle> --screen --json`. For folder trust, hook review or a required handover, route the action to the [orchestrator](../../bots/orchestrator/SOUL.md#ask-once-on-the-item-decision-118). Only the orchestrator asks once on the existing project item under **Needs you**. Name the workspace, account and tab, the choices on screen and how to confirm. Never answer for the owner or repeat the question in chat. On reply, return the item to **In progress** and recheck the same tab.
   The script opens coordinators first, then personal sessions, one at a time. A session counts as opened only once its tool is running it. It never reopens a worker. It passes recovery instructions as the coordinator's first prompt without pressing Enter in a restored tab.
   For a restored Claude coordinator the old terminal is fenced. The orchestrator asks the owner to type `! orca orchestration run-use --id <run id>` as one line starting with `!` at Claude's own input line in the reopened coordinator tab. This fallback applies to a restore (decision 100). A planned restart binds its new tab itself. For Codex, request a handover only if the run binding does not match. The prompt points to `~/.zeroe-agentic/last-restore.md` when the run has cut-off workers.
   It refuses, and opens nothing, when run from `claude -p` or from a worker, or when it cannot read Orca's records or the running processes. Then report its reason and the manual way below.
4. Report to the person in plain words, from the script's output:
   - what was reopened, by name, and which tab is the coordinator;
   - anything that failed to open;
   - workers that were cut off, and that their coordinator now has the list;
   - sessions that were already open and left alone;
   - anything skipped and why;
   - older sessions that are available but were not reopened, and how to open one: in Orca, open a terminal in that project and run `claude --dangerously-skip-permissions --resume <session id>` or `codex --dangerously-bypass-approvals-and-sandbox resume <session id>` as appropriate.
   This session was only the launcher. Say the person can close it, unless they want to keep working in it.

# Rules

- Never open a session that is already running. The script checks running processes and skips any folder that already has a session open. Do not work around a skip or a refusal.
- Never reopen a worker yourself. A cut-off worker is its coordinator's call: it checks the workspace, then resumes the worker's session or starts a fresh one from the handoff note.
- Never read a session's transcript or quote anything from it. This skill works from folder names, session ids, flags and Orca's records. With no register, the script reads one label from the top of a session file, `entrypoint`, to tell a `claude -p` run from a session a person typed into, and nothing else. Many sessions belong to client work.
- If the script fails twice with the same error, stop and report the error and what you tried. Then give the person the manual way: in Orca, open a terminal in the session's folder and run `claude --dangerously-skip-permissions --resume <session id>` or `codex --dangerously-bypass-approvals-and-sandbox resume <session id>` as appropriate.

# What it does not bring back

Unsaved editor changes, browser tabs, dev servers and terminal scroll-back. Local databases run as background services come back by themselves.
