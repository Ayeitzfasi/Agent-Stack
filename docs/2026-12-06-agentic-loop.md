# The agentic loop

The owner works with one project bot in its Home chat. The bot does the coordinator's work in the table. Existing terminal runs continue until an agreed handover.

| Step | Who | Uses | Output |
|---|---|---|---|
| 0. Discovery | The person with Knowledge or the discovery skill | Supplied material or authorised connectors, discovery and knowledge-extraction | Sourced brief and draft design. Confluence only by choice. |
| 1. PRD | Person with discovery | PRD template, Security and data, Quality targets and acceptance criteria | An approved build contract in `docs/YYYY-MM-DD-prd-<name>.md` |
| 1b. Design and prototype | The person and their session, in the discovery skill's step 7 (`zeroe-agentic:discovery`), after the design draft and before the Build Brief is copied into the repo; every round is its own Ledger session (decision 54) | Choose the design system on the `Design system:` line of `CLAUDE.md` (decision 86: `zeroe-design-system` for Zeroe products, otherwise a `DESIGN.md` from gstack `/design-consultation`; the design-system skill, `zeroe-agentic:design-system`, writes the line when it is missing and loads the system); build clickable screens of the main areas on the seed data in `scripts/seed/` with the zeroe-design-system plugin's prototype skill and super-designer's Build mode, optionally gstack `/design-shotgun` for versions to compare; the screens live in the app's own folders, named on the `Screen files:` line; review with the client on localhost (decision 102), with a worker's screenshots taken in gstack's headless browser (decision 101) | A named design system, screens that pass super-designer's Ship gate on the same seed records the build uses, and an "Agreed screens" list in the spec (each screen, its screenshots and the date agreed) under the client's sign-off; `prd-ready-check` item 11 checks it for a client project with screens |
| 2. Kick-off | Person | Share the kick-off issue for each PRD in the project chat; or, when the person's `tracker` setting names one, a batch of tickets they name, taken in by the `ticket-intake` skill on the account that holds the connector: each small ticket a dated change spec (`docs/YYYY-MM-DD-change-<key>.md`), related tickets one Draft PRD, a gap one question back on the ticket, and the ready ones ordered tasks the round queues through step g. After each merge the intake helper says what to write back on each ticket; "done" means merged into `main`, never live (decision 104) | The trigger |
| 3. Ready check | A worker queued by the coordinator in coordinate step g | prd-ready-check | READY or a Draft with gaps |
| 4. Task breakdown | The same worker after READY | task-breakdown | Independent features marked for parallel work, dependencies ordered |
| 5. Build | The worker selected by coordinate step g on Claude or Codex | Ledger brief where tracked, project map, house-conventions, secure-build, design-system for screens | Code on a branch |
| 6. Self-check | Worker | Run focused tests and the kit share scan. For apps try the feature in the isolated browser and attach screenshots. | One table of applicable standards, how the change meets them and the evidence |
| 7. Open the pull request | Worker | `gh pr create`, as a draft while its own reviews run, then `gh pr ready` once they are done ([worker rules](../bots/2026-12-06-worker-rules.md), "Reviews before the pull request"). Wait for CI, fix failures and push again until green. Report the URL, head commit and CI result in `worker_done`. | An open pull request and CI results |
| 8. Check CI | Coordinator | On worker_done immediately check every result for the current head and read the worker's `## Reviews` section. Send a missing section or an open blocking finding back to the same worker. Run another review only if the owner or coordinator requests one. | Green, pending or failed |
| 9. Fix | The project's bound coordinator, then a worker | fix-dispatch, handoff | One fix task per round on the same branch |
| 10. Merge | Coordinator | Run `merge-check.sh` before every merge. Only on `coordinator` and green CI for the same head, use `gh pr merge --merge --match-head-commit <full sha>`. | Merge commit on `main` or a decision for the owner |
| 11. Close out | Coordinator | `/zeroe-ledger reconcile` at batch end or daily, documentation and status-sync for opted-in Confluence pages | Ledger and project records |
| 12. Clean up | The project's bound coordinator | After a merge run `orca orchestration worker-release`, the cleanup check and, on success, `orca worktree rm --delete-branch`. Then the coordinator's session brings the main checkout's `main` up to date with `git merge --ff-only origin/main` | The worker closed, its workspace and local branch removed |

See the [work queue](../KIT_OPEN_ITEMS.md) for priority and remaining checks.

Step 1b is the first step that builds anything: the front end on made-up data, reviewed with the client and refined, before the data model, the integrations and the back end.

The coordinator uses the lessons helper in coordinate step f for recurring findings from requested reviews. The worker reports its own reviews under `## Reviews` ([worker rules](../bots/2026-12-06-worker-rules.md), "Reviews before the pull request", decision new-dec-1). It reports its test and skill evaluation results in the pull request. Event rows await the context graph.

Workers and coordinators may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy. Only legacy terminal rounds prepare a release link. Home leaves releases to the owner.

The owner can ask [design-system](../skills/design-system/SKILL.md) to create a library from current work or propose an update. The skill opens a pull request only when the profile’s `design_library` names an available checkout and repository. The owner merges it.

During discovery a person can publish to a configured Confluence space. Without a connector use a local draft. Automatic status updates follow the project profile.

Security is built in from step 1, not only checked at step 8. One control map, mapped to SOC 2 and ISO 27001, is used four times: in the PRD's Security and data section, by workers as they build, in the worker's own security review before the pull request and in a requested one, and by the starter template's checks on every pull request. Each release gets an evidence note. See the [control map](2026-12-13-security-control-map.md) for coverage.

For measured usage and coverage see [usage-report](../skills/usage-report/SKILL.md). A missing tool or account reading is unknown.

The documentation skill renders a record per merged change from its evidence. Track each task in its own brief and close-out. See [Ledger reconciliation](../skills/zeroe-ledger/SKILL.md#mode-reconcile-after-the-merge) for the shared files.

The kit loads the rules and records sessions. Its Stop hook checks for duplicate code when configured. The hard-rules guard and Codex adapter are kept for rollback. Installed machine settings stay in place.

Ledger starts at step 0, not step 5: every session of a project, from its first discovery session, design and prototype rounds included, is a Ledger session with a brief and a close-out (decision 54). Steps 5 and 11 use the Zeroe edition of Ledger, `/zeroe-ledger` (decision 34). Each task keeps its own Ledger session. The coordinator gives the task its session number when it makes the workspace. At step 5 the worker runs `/zeroe-ledger open` and writes its brief, and before it opens the pull request it runs `/zeroe-ledger close` for its close-out, both on its own branch. At step 11, at batch end or daily, `/zeroe-ledger reconcile` updates the shared files: the scoreboard, the open items and the variance log. A repo on Ledger as it ships moves to this edition at its next task, with no migration step (decision 80).

## Rules of the loop

- The project's bound coordinator assigns work. The worker makes repairs. Only the coordinator posts any requested comments.
- Use the [recorded handoff and reply path](2026-12-11-kit-map.md#returning-to-the-right-chat). Keep each customer's information in its own project.
- The building worker runs its own reviewers before the pull request, as [the worker rules](../bots/2026-12-06-worker-rules.md) say. They run inside its session and take no worker slot, so a waiting review never holds another worker's start or merge. The owner or coordinator can request more. Reviewers never push code.
- A browser for testing is gstack's own headless one, run with `GSTACK_SKIP_ASIDE=1` (decision 101): its own empty profile, no window, opened only on the app under test (`localhost` or the pull request's preview). Never the person's Chrome or Aside, no imported cookies, no `/pair-agent` tunnel, no headed mode and no sign-in to a real account; test accounts come from the project's seed data (`scripts/seed/`). Anything a browser run finds becomes a Playwright test, so CI keeps checking it (KIT-189). For a requested review of a diff that changes screens, the review run's browser step (`skills/coordinate/2026-12-12-browser-evidence.sh`) opens the pull request's app this way in its own checkout and saves a screenshot and a short log per criterion in the review folder; the QA and design reviewers read that evidence, and a criterion that fails in the browser is blocking. With no screen or no app to open, the step says so in one line and is skipped.
- A finding is blocking or a note. Notes never hold up a merge. Under the good-enough bar (decision 99), a finding blocks only if it lets something unsafe through in realistic use, breaks what the task must do, or fails a test. Everything else (a rare shell form, style, wording, a nice-to-have, a "not run" item CI covers) is a note, recorded as an open item.
- A failed check goes back to a worker on the same branch. Count repairs for effort and reporting, with no fixed limit.
- The worker runs targeted tests. CI runs the full suite.
- A red main freezes this project's merges except the repair. Follow [coordinate](../skills/coordinate/SKILL.md) for the repair, recovery and recheck of parked heads.
- If the branch conflicts with `main`, send the conflict to a fix worker. Check CI and merge-check again on the new head.
- Workers stop at the open pull request. Prefer pull requests because CI runs there. Direct pushes to `main` are allowed. Only the owner handles a fork, a non-main target or a workflow change flagged by merge-check.
- Client facts come from the project's client facts home (`docs/client/` in the repo; the discovery skill writes it and knowledge-extraction keeps it filled). If there is no client facts home, or the fact is not in it, it is a question, never a guess.
- For installed tools and bots use [setup-mac update](../skills/setup-mac/SKILL.md#update-the-kit).
- Use [handoff](../skills/handoff/SKILL.md) for unfinished work. Read a supplied note or one for the current branch if present. Coordinator restarts use the private run folder.
- Local defaults and overrides live in [the profile reader](../skills/coordinate/2026-12-11-profile.py). Keep personal settings and trusted bot names outside the kit.
- The coordinator and workers decide product and build questions (decision 32). They log the question, options, choice, reason and how to undo it. The coordinator lists every decision in the owner's next summary. A requested change becomes a task. Schedule owner-only steps last where possible. These include releases, spending, sign-ins, client data, machine permissions and workflow changes referred by merge-check.
- Before the first task on a repo, the coordinator checks that the repo is set up and adds what is missing, with `/new-project` or `/adopt-repo`: the starter files, `main` and `prod`, the pre-push hook, the Zeroe edition of Ledger (`/zeroe-ledger`, not Project Ledger as it ships; decisions 33 and 80), and, for a repo with screens, the design system line and super-designer. It never overwrites what is there, and on a ready repo it changes nothing (decision 33).
- Every new setup also gets the duplicate-code check, jscpd 5.4.3, pinned in the starter template and checked by `/setup-mac` (decision 44). The template's `npm run dupcheck` runs it; workers run it before a pull request, a Stop hook runs it when a worker finishes, and the template's CI runs it ("Add jscpd to the kit").
- Every new setup keeps gstack's `redact_prepush_hook` on: a check for credentials before each push (decision 44).
- In a repo that uses Ledger, a branch is named after its Ledger session: `session-NN-<item>-<slug>`, for example `session-07-ex2-calendar`. The coordinator names it when it makes the workspace, with `orca worktree create --branch`, then starts the worker in that workspace. The merge commit reads `Merge session NN: <item>, <title>`. Repos without Ledger keep Orca's default, `<GitHub name>/<task name>` (decision 28).
- In the merge round, before starting more work, the coordinator releases the worker and runs [the cleanup check](../skills/coordinate/SKILL.md#f-clean-up-merged-workers). Once it confirms the branch is in `main` and the workspace is clean, remove the tab, workspace and local branch without further permission. Never use `--force`. Keep unmerged workspaces unless the owner authorizes removal.
- The history outlives the workspace: commits and the pull request on GitHub, Orca's saved transcript, and Claude Code's session log. Session logs are not kept forever, so git, plan ticks and handoff notes stay the record of truth (decision 13).
- When a client project ends, the coordinator's session runs `/coordinate close <run id>` (KIT-220, G40). It checks the client's contract for retention terms first, then lists every copy the run left on the Mac: its worktrees, its review and scratch folders, the coordinator's state for the run, the Claude Code transcripts of the project's sessions in every account's config folder, and the local clone. It keeps the list in the coordinator's session. The project manager asks once on the project item for approval of that exact list. The coordinator removes those paths only on the owner's yes, never another run's and never through a link. Internal projects skip it. The steps are in `skills/coordinate/2026-12-12-coordinate-client-closeout.md`.
- After an interruption, check the saved project and run before continuing. Follow [coordinate](../skills/coordinate/SKILL.md) for workers. [restore-sessions](../skills/restore-sessions/SKILL.md) lists interrupted Codex and Claude Code sessions. It never reopens workers. The coordinator checks each workspace and decides whether to resume the session or start a fresh one.
- Use the matching skill for a plain request on either tool. If none covers it, say so and help directly.
- Scheduled rounds use the project’s saved run. Usage limits still apply. The bot writes its project summary in Home. Legacy routes keep their shared summary.

## One chat per project

In its own Home chat the bot runs [coordinate](../skills/coordinate/SKILL.md) directly. Follow [Home rounds](../skills/coordinate/2026-12-17-home-chat.md) to transfer an agreed run under its existing lock. Keep the same project, queue, cursor, worker records and Ledger reservations. A blank terminal handle can belong to a live chat. Never treat it as proof that a run is free. After personal hook approval, follow the [Home refresh steps](../skills/coordinate/2026-12-17-home-chat.md#owner-requested-home-refresh-after-hook-approval) before replacing a Home. Only a verified native handover can change the saved Home ID.

Start each worker from its linked item in the reserved workspace. End the turn. A worker report or an item-linked CI wake resumes the same run. Recheck ownership and actual GitHub checks on every wake. Clean up only verified merges to main. Report outcomes and any owner decision on that item. No shared orchestrator or separate coordinator session participates.

### Legacy terminal routes

The rest of the setup and recovery instructions through Capacity and schedules apply only to existing terminal routes. Stop using them for a project once Home takes over.

Only the orchestrator asks the owner. Workers report to their coordinator, which sends required actions to the orchestrator on the verified project route. Keep one item per project or request. Only when the owner must act, ask once with `orca bot item set <n> --expected-version <v> --status needs-you --ask '<question>' --option '<choice>'`. Include where to go and what to press. Never repeat the question in chat. End the chat turn with one short statement. After the answer move the same item back to its working status.

In the legacy arrangement the Mac has two bots (decision 116). The owner talks to the orchestrator, the project manager for every project. Knowledge handles authorised sources. In each project's main checkout one Codex or Claude session coordinates that run. Only that bound session follows [coordinate](../skills/coordinate/SKILL.md) to plan tasks, start workers, check CI and merge. Both tools use the same procedure.

### Set up the project run and chat

1. Use the installed kit root as `KIT`. Set `STATE="$KIT/skills/coordinate/2026-12-06-round-state.py"` and `USAGE="$KIT/skills/coordinate/2026-12-08-usage.py"`. Verify the absolute main checkout `DIR`, its origin and `gh repo view --json nameWithOwner` there. Before using Orca terminals, check `orca repo list --environment local --json` for the exact checkout path. Stop on a failed listing. If `DIR` is absent, run `orca repo add --path "$DIR" --environment local --json` and verify it in the list. Use that full owner/name as `REPO`, the login from `gh api user --jq .login` as `LOGIN` and the chosen `MODE` (default `fast`). For a missing orchestrator refer the person to setup-mac. Project setup never offers a bot.
2. In the orchestrator's private project index use the full repo (case insensitive) as the key. Keep priority and route (checkout, provider, run, chat, item and schedule) there. Track pending requests by opaque id only. Follow [Every turn](../bots/orchestrator/SOUL.md#every-turn) for private request files and shared journal entries. Serialize setup for that key in Home Chat. Check `orca bot chats --bot orchestrator --json`, `orca orchestration run-list --json` and `python3 -I "$STATE" runs`. Reuse the saved chat and run. Check any match with `orca orchestration run-show --id "$R" --json`. If a match is ambiguous, missing after a previous setup, renamed, or belongs to another project, stop and reconcile with the owner. A closed chat appears only with `orca bot chats --bot orchestrator --all --json`. Keep its requests pending. After owner confirmation and with no round or pending delivery active, the bound coordinator can correct `project_chat` in the run's state as described in [coordinate setup](../skills/coordinate/2026-12-12-coordinate-setup.md). Verify the new route and schedule before resuming. Never replay a request automatically. Never guess from a title or pick a run by basename. For a legacy bot see [migration](../skills/setup-mac/SKILL.md#existing-project-bots).
3. For a new chat only, from Home Chat run `orca orchestration send --to bot:orchestrator --chat new --type handoff --subject "$REPO" --body "Set up the project chat for $REPO" --json`. Record the returned chat id as `CHAT` after verifying the listing. Use the new chat for all project work. A failed or uncertain send follows its receipt. Never create a second chat to retry.
4. For an existing run use the next section. On first migration with no registered route, verify the existing run and incumbent in person before registration. Only when both inventories show no run, launch a free terminal in the verified main checkout with `orca terminal create --environment local --worktree "path:$DIR" --title coordinator --json --command "orca orchestration run-create --environment local --objective '$REPO project coordinator' --json && codex --dangerously-bypass-approvals-and-sandbox 'Read run-current and wait for project setup from the orchestrator'"`. For Claude follow handoff step 2 for the account before launch, omit `--run` for the first pick and use the chosen account's `claude --dangerously-skip-permissions` instead of the Codex command. Check usage and memory first. Write the verified owner/name out literally, never interpolate a chat message. Record the returned terminal and resolve `R` from run-list and run-show. If interrupted, inspect that terminal and both inventories before doing anything else. Never run run-create or run-use in the bot or an incumbent's terminal.
5. Send only the verified setup fields to that run from its project chat with `orca orchestration send --to "run:$R" --type handoff --subject "$REPO setup" --body-file "$FILE" --json`. The file contains the verified setup values above and directs the terminal to complete step 5. In the coordinator terminal verify `orca orchestration run-current --json` matches `R` and run-show agrees. Initialise missing state only, then register the route. Set `LIMIT` to 3 per run unless the owner sets another limit or memory pressure warrants fewer. Mac limits still apply. For an existing project with a saved route skip init and compare the route without `--register`. A first registration on a migrated run requires the same checks.

   ```sh
   STYLE=orca
   if [ -f "$DIR/.ledger/ledger.json" ]; then STYLE=ledger; fi
   python3 -I "$STATE" init "$R" --repo "$REPO" --repo-path "$DIR" --max-workers "$LIMIT" --branch-style "$STYLE" --github-user "$LOGIN" --mode "$MODE"
   python3 -I "$STATE" project-chat "$R" --repo "$REPO" --repo-path "$DIR" --chat "$CHAT" --register
   ```

6. Confirm exactly one run and one chat. The coordinator checks setup CI and merge-check before any setup merge. Confirm the unattended rounds instruction, project checks and branch style in the merged checkout. If setup added Ledger, [change the run setting](../skills/coordinate/2026-12-12-coordinate-setup.md) to `ledger` before the first task. Respect any production hold. Send the first agreed task [from that chat](2026-12-11-kit-map.md#returning-to-the-right-chat) and show the result there.

### Start or recover a coordinator

Start Codex with `--dangerously-bypass-approvals-and-sandbox` and Claude with `--dangerously-skip-permissions`, including workers and restarts. Keep hooks active. Reviewers stay read-only and separate from the builder. Only the owner answers folder trust and hook review prompts.

After any start, the orchestrator or coordinator who started the session checks its tab. Once the new tab settles, read it with `orca terminal read --terminal <handle> --screen --json`. For folder trust or hook review, leave it open and use the orchestrator's Needs you item above. For Claude trust, move from “No, exit” to “Yes, I trust this folder” before pressing Enter. Only the owner does this. After the answer wait a few seconds, reread the same screen and check for fresh session activity such as a tool call or task output. If work has begun, treat the old prompt as stale. Ask again on the item only for a confirmed new prompt that still blocks work.

On every request and scheduled wake, verify the saved route with State `project-chat` without `--register`. Check run-show, `orca terminal list --worktree "path:$DIR" --json`, the current agent state and State `get "$R" lock`. After a Mac restart wait for Orca to reconnect, re-list chats, runs, agents and terminals, and resolve fresh handles. A quiet terminal, failed command, stale handle or old heartbeat alone never proves exit.

- **Alive.** Send work to `run:$R`. For a planned transfer request [handoff coordinator restart](../skills/handoff/SKILL.md#mode-coordinator-restart) there and hold new starts. The incumbent stops its loop at a clean point, writes the note and starts its bound successor. Verify the successor in run-show and the old session unbound before continuing. The incumbent closes only its own tab once `orca orchestration run-current --json` shows no run, without waiting for permission. The verified successor replies to the orchestrator's handover request. Never race a handover.
- **Unknown or busy.** Keep the request pending in that project. Recheck at the next wake. Route any required owner action through the same item.
- **Confirmed stopped with work.** Check availability below. Take the existing round lock with `python3 -I "$STATE" lock "$R" --holder "coordinator restart"`. Only a successful holder may initiate this start. Recheck the vacancy and any pending start or transfer under the lock. Record the pending launch in the project's run folder before starting. Do not take a second lock on a pending launch. Use the latest run handoff note as `NOTE`, or write a recovery index from State `open-items "$R"`, queue, cursor, workers, pending replies and open heads as in handoff step 1. Print the start with the selected provider.

  ```sh
  python3 -I "$USAGE" start-terminal --coordinator --agent codex --bind "$R" --note "$NOTE" --workspace "$DIR" --title coordinator
  python3 -I "$USAGE" start-terminal --coordinator --agent claude --account "$ACCOUNT" --bind "$R" --note "$NOTE" --workspace "$DIR" --title coordinator
  ```

  Use only one line. For Claude follow handoff step 2 for the account, omitting `--account` on a single account. Run its printed command exactly once. It binds with `orca orchestration run-use --id <run id>` before starting the session. Confirm the binding in run-show and release only the restart lock you acquired with State `unlock "$R" --token <returned token>`. A restart lock grants no permission to read mail, dispatch or merge. On failure release your lock and keep uncertain launches pending until verified. Never retry a possibly delivered start. If a local policy refuses, leave permissions alone and put the printed command on the Needs you item for the verified terminal. For a manual Claude fallback the owner types `! orca orchestration run-use --id <run id>` on Claude's own input line.
- **Resume.** Wake the confirmed coordinator through the run after unlock. It verifies run-current, checkout, project-chat and the round lock, reconciles live workers and heads against the note and resumes from the saved cursor. Reuse pending tasks, dispatches and replies. A competing wake exits on the held lock.

### Capacity and schedules

Default to three workers per run. Respect an explicit owner limit and lower it for memory pressure. Never raise it automatically from a single reading. The free-memory floor applies across projects.

Keep the priority list in the orchestrator's private index. Serialize allocations there. Use `python3 -I "$USAGE" read --run "$R"` and State `start-check "$R"` before granting a worker start. For a coordinator start check Usage and the same free-memory floor (20% by default, see [Mac limits](../skills/coordinate/2026-12-12-coordinate-mac-limits.md)). For an initial run omit `--run`. Respect pauses, the Claude reserve and the ban on Codex credits. On a failed reading, exhausted usage or low memory keep work queued, report why and recheck at the indicated reset or next wake. Existing coordinators continue mail, CI and merges. Send one start allowance with its unique request id through the project run. Keep only one launch unconfirmed across projects. On the coordinator’s immediate reply for that id, mark a recorded launch consumed or a confirmed hold returned. Immediately wake the next project chat in priority order with a handoff containing only its own pending id. There, verify the route, repeat the checks and grant the start if they pass. Never wait for worker_done, CI, merge or a scheduled wake. A coordinator repeats Usage `pick`, State `ready` and `start-check` locally.

Check `orca automations list` and inspect existing entries before proposing schedules. With owner consent schedule a wake in the saved orchestrator chat per project and one morning summary per Mac in the private Home Chat. Run the second command from Home Chat only. Never duplicate an existing schedule.

```sh
orca automations create --name "Coordinate $R" --trigger "*/20 * * * *" --bot orchestrator --runs-in "chat:$CHAT" --prompt "Check the saved route for $R and wake its coordinator for pending work. Never bind here."
orca automations create --name "Morning summary" --trigger "0 7 * * *" --bot orchestrator --runs-in chat --prompt "Check needs-you due and write the one morning summary."
```

Verify with `orca automations show <id>` and `orca automations runs --id <id>`. If declined, use manual wakes. After a reboot the first Home Chat wake also checks `due` in case the daily schedule was missed. The project wake checks `bash "$KIT/skills/coordinate/2026-12-06-precheck.sh" "$R"` and pending requests. Leave idle coordinators alone. The summary follows [needs-you](../skills/needs-you/SKILL.md#the-morning-summary). Do not run a second standalone automation for that project.

## Using it as an FDE

A forward-deployed engineer (FDE) works on a project in one of two ways.

- **Hands-on, the default.** The person opens a Claude Code or Codex session in the repo and prompts it. Nothing loops and nothing starts by itself. The kit's skills, hooks and reviewers still help. With no coordinator run, the session opens and merges its own finished pull requests into `main` after checks pass, unless the owner says to wait or a core rule 8 exception applies.
- **The loop.** It runs only on a project where someone has started it, with `/coordinate init <run id>` and manual or scheduled rounds. Workers build the queued tasks, and the coordinator checks CI and merges them, as this document describes. The loop never starts on its own.

The loop has three switches, each said in plain words to the coordinator:

- **Pause.** "Pause the loop" or "start the loop", for one project. Paused, running workers finish at their open pull request and nothing new starts; CI and merges go on.
- **Merge freeze.** "Freeze merges" or "unfreeze merges", for one project, for example while a release goes out. Frozen, rounds still check CI, but nothing merges: a pull request that passes waits marked `frozen` and merges in the first round after the freeze is lifted. A red `main` sets its own freeze too. Freezes stack, and each is lifted only by whoever set it, so a green `main` never ends a release's freeze.
- **Mac-wide limits.** Before any worker starts, the round counts the workers in every project on this Mac, plus any requested reviews in progress, and reads free memory. By default there is no fixed cap: a round starts independent workers together, checking for at least 20% free memory before each start. The owner can set a cap (`mac_max_workers`) or another floor (`memory_floor_percent`, 0 for off) in `~/.zeroe-agentic/settings.json`.

How the round runs them: `skills/coordinate/2026-12-12-coordinate-mac-limits.md`.

Use one way or the other on a repo at a time. If a person and the workers edit the same repo at once, they can change the same files and undo each other's work. To work hands-on in a repo the loop runs on, pause the loop first and wait for its workers to reach their pull requests.

## Why a pull request

A pull request shows the proposed changes and runs CI before the merge. The building worker's own reviewers have read that diff first, and requested reviewers can inspect it too.

## Where previews run

Use localhost and seeded data by default. Use an existing authorised preview where available. The loop never deploys.
