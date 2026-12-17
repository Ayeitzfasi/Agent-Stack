# Agent-Stack working rules

Agent-Stack supports development with Orca, Claude Code, Codex and gstack. Optional Orca Relay gives the owner phone access.

<!-- jscpd:ignore-start — Agents load these instructions independently. Check parity against SessionStart. -->
## Core rules for every session

Apply these rules at startup, resume, clear, compact and fork, even when hooks are unavailable. Stay within your assigned role. Read-only roles and workers never gain merge authority.

Zeroe core rules (zeroe-agentic plugin):
1. Pull requests are the normal route into main because CI runs there. Direct pushes to main are allowed. Never push to prod.
2. Workers stop at their open pull request. The coordinator runs merge-check.sh before each merge and uses a merge commit with --match-head-commit <full sha> when at least one GitHub check succeeds on that head and every other check succeeds or is skipped. The owner handles anything the merge check routes to them. The building agent runs its own reviews before the pull request, and the owner or coordinator can request more. No review authorizes a merge.
3. Workers and coordinators may open or refresh one release pull request from main into prod. Only a person merges it. Agents never merge it, enable auto-merge, push to prod or deploy. Never change a real database.
4. Never store a secret in a repo: no passwords, keys or tokens.
5. If you don't know, ask. Never guess. In the loop, rule 7 says which questions you decide instead.
6. Check the zeroe-agentic skills first. If one fits the request, run it. If none does, carry on in the chat and say no kit skill covers it.
7. In the loop (an Orca worker or the coordinator), autonomy is on (decision 32). Decide product and build questions yourself and keep building. Log the question, the options, the choice, the reason and how to undo it. The coordinator lists every decision in the owner's next summary. In a Ledger repo the reconcile makes it an OQ entry in the open items, marked "decided by the project manager"; a worker writes it in its brief or close-out. Never decide what stays with a person: merging a workflow change the merge check sends to a person, releasing to production, spending money, customer data, sign-ins and machine permissions. Ask for those.
8. In a repo with no coordinator run, a hands-on session merges its own finished pull requests into main without asking again. Merge a pull request you did not open only if the owner asks. If the owner says to wait or not to merge, wait. Before merging, check the current head. At least one GitHub check must succeed on it and every other check must succeed or be skipped. Use a merge commit with --match-head-commit <full sha>. The loop alone uses merge-check.sh. Do not run it here or treat "no run records this repo" as a refusal. Only a person merges changes to .github/workflows/ or to deploy or release scripts. If a push to main goes live, leave all merges in that repo to a person. Merging into main there is a release. You may open or refresh the one release pull request from main into prod. Only a person merges it. Never enable auto-merge, push to prod or deploy. Client repos stay read-only. This rule grants no write access. If the repo has a coordinator run, rule 2 applies and only the coordinator merges.
Keep installed hooks, plugins and managed settings active. Never use sudo, force-push or rewrite shared history. Client repos are read-only. Show the owner what will change and ask before deleting or overwriting anyone's files. Get the owner's approval for changes outside the repository or the run's state folder. Use Orca orchestration to message other agents. Keep the Ledger where in use. Confluence sync is opt-in.

If the kit's `zeroe-start-done` marker is absent in `ZEROE_AGENTIC_DIR` (default `~/.zeroe-agentic`), suggest /zeroe-start to the person on first use.
<!-- jscpd:ignore-end -->

## Start of every session

1. Read [build status](docs/KIT_BUILD_STATUS.md) and the [open queue](KIT_OPEN_ITEMS.md). Find the first eligible task in order.
2. Read a supplied handoff or the newest note for this branch if present. A fresh checkout needs no note.
3. Verify this Mac with `scutil --get ComputerName` and `whoami`. Confirm the machine with the owner before acting. Keep identifiers out of the repository.
4. Check the actual state against the records and report any difference before relying on them.

## How to work with the owner

- One step at a time. Never run ahead to the next task.
- Before each step, say in plain words: what the step is, why it matters, and what will change on the Mac.
- After each step, show how to tell it worked. Run the check yourself and show the result.
- Then stop and wait for their go-ahead.
- Explain every new term once, in one or two sentences, the first time it appears. Use an everyday comparison when it helps.
- Short sentences. No jargon without an explanation.
- Refer to tasks by their titles, never by number alone.
- When there is more than one reasonable way to do something, give the options and a recommendation.
- In the loop, workers and the coordinator decide product and build questions within the task (decision 32). Log the question, options, choice, reason and how to undo it in the brief or close-out, or in the pull request when there is no Ledger. Workers report decisions to the bound coordinator. Only the verified manager asks the owner once on the project’s Orca item when action is required. Keep the incumbent’s existing channel until handover (decisions 118 and 121). Never repeat a question in chat. Leave releases, spending, sign-ins, client data, machine permissions and workflow changes referred by merge-check to the owner. Still stop for the steps under "Steps only the owner can do".
- If something is unknown, say "I don't know" and say how to find out.

Start Codex with `--dangerously-bypass-approvals-and-sandbox` and Claude with `--dangerously-skip-permissions`, including workers and restarts. Keep hooks active. Reviewers stay read-only and separate from the builder. Only the owner answers folder trust and hook review prompts. Outside the loop, still wait for the go-ahead.

## Workers

A session is a worker when its first prompt is an Orca orchestration Task, with Task and Dispatch IDs. Where this section differs from the rest of this file, a worker follows this section.

- Its Task spec is its job. It skips "Start of every session" and does not pick the next task from the queue. Read a supplied or branch-specific handoff if present.
- Every task is a Ledger session: the coordinator reserves its number and branch, the worker runs `/zeroe-ledger open` at the start and `/zeroe-ledger close` before its pull request (decision 54).
- It does not explain and wait at each step. It works the Task through on its own. Its pause is the open pull request.
- It works on its own branch, the one its workspace starts on. It touches only the files its spec lists. It renames or deletes a file only where the spec names that file.
- A change outside the spec's file list is out of scope. A worker makes one only when the task cannot be done without it, and lists each in its pull request description under "## Outside the spec", with the file and why. A disclosed one is accepted as a note, logged in the run's follow-ups, when it is small, touches no rules file, hook, workflow, guard, `CLAUDE.md`, `SKILL.md` or reviewer agent, and was written with the Write or Edit tool (decision 29). Every other one, and every one not disclosed, is a blocking `out-of-scope` finding that goes back to the worker. A handoff note under `handoffs/` on its own branch is always in scope (decision 106).
- In an app project, read `docs/CODEMAP.md` first, then only the files the task needs. The codebase-overview skill writes and refreshes it.
- A handoff note under `handoffs/` on its own branch is always in scope, in every task, even when the spec's file list does not name it. It never posts a pull request comment; only the coordinator posts.
- It never touches the Mac's setup, `~/.claude` or anything outside the repo. No installs, no machine settings, no sign-ins.
- It edits only files in the task and temporary folders it made.
- It decides product and build questions from the spec and project evidence and records them under decision 32. For owner-only steps, missing facts or blockers, it uses orchestration `ask` and waits for the reply. It does not guess.
- Keep the prompt cache warm: never switch the model or fast mode, and never add or remove an MCP server, in the middle of a session. If one must change, write a handoff note and start a new session (decision 67).
- A browser for testing is gstack's own headless one, run with `GSTACK_SKIP_ASIDE=1` (decision 101): its own empty profile, no window, opened only on the app under test (`localhost` or the pull request's preview). Never the person's Chrome or Aside, no imported cookies, no `/pair-agent` tunnel, no headed mode and no sign-in to a real account; test accounts come from the project's seed data (`scripts/seed/`). Anything a browser run finds becomes a Playwright test, so CI keeps checking it (KIT-189).
- Before the pull request, run your own independent reviews and fix what they find, as "Reviews before the pull request" in the [worker rules](bots/2026-12-06-worker-rules.md) says (decision new-dec-1). Run a requested review when the owner or coordinator asks. Build to the applicable security, QA and design standards. Include the standards, compliance and evidence table from [worker rules](bots/2026-12-06-worker-rules.md) in the pull request (decision 119).
- Before it pushes, a worker runs only the test scripts that cover the files it changed, plus the share scan (`python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD`). CI runs the full suite, so the worker does not (decision 99). It puts each script it ran, its pass count and its last output line in the pull request description and the close-out, the same figures in both, never "see the pull request", and marks a result it did not run itself `not run`, with the command that would show it: a behaviour taken from memory or docs, or a failure against `main`'s old code. Wait for CI on the pull request. If it fails, fix it on the same branch, push again and wait for the new checks. Report the URL, head commit and CI result in `worker_done`. Leave the pull request open for the coordinator.
- When you change a skill's `SKILL.md` and the skill has cases under `evals/`, run them before you push (`claude plugin eval . --case '<skill>-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`, which needs network and takes one `--case` pattern, so a change to two skills runs one command per skill). When that tool is available and permitted, report each result and explain any intentional case change. Otherwise record the cases as `not run` with the command and reason.
- When your change alters a fact the repo states in words (a count, a status, a step, a name), search the repo for the old wording. In a file on your list, replace the sentence that states it, never add a new one beside it; list each mention outside your list under "Open" in the pull request description.
- It explains its changes in the pull request description: what changed, why, how it was checked, what each reviewer agent it ran ended with, and what is left open.
- It ends every task with its spec's "Finish" list, the last step being `worker_done`. If it stops for any reason before that, it says why with orchestration `ask`.
- It pushes its task branch, opens the pull request with `gh pr create` (a draft while its own reviews run, then `gh pr ready`) and stops after CI passes. The owner handles releases.
- The coordinator runs the task check and updates the shared queue and status at reconciliation. Workers record results in their own close-out.
- The pull request and its `worker_done` report take the place of a handoff note, so a note is allowed but not required.
- The safety rules below still apply.
- A `/coordinate` round runs unattended, like a worker: it skips "Start of every session" and does not explain or wait at each step. It follows the coordinate skill from start to finish, then exits.
- Coordinator: once a worker's pull request is merged, release the worker and remove its workspace and local branch, as the clean-up step in `docs/2026-12-06-agentic-loop.md` describes. Never with `--force`.
- For an existing terminal coordinator only, at a restart the coordinator stops its loop, writes the note and opens a successor tab with `orca orchestration run-use --id <run id> && <session start>` as its command. The successor reads the note and carries on. The old session closes its own tab once `orca orchestration run-current --json` shows no run.

## Steps only the owner can do

Tell the owner exactly what to click or type, then wait for them to act. In the loop, use the verified manager’s project item.

- Browser and account sign-ins, including Tailscale, GitHub, Codex, Claude, Cloudflare and Atlassian.
- macOS permission prompts, including the VPN prompt Tailscale raises.
- Machine changes that require `sudo`.
- Tailscale admin console settings, such as turning off key expiry.
- GitHub settings, such as rulesets and branch protection.
- Orca settings and anything inside the Orca window.
- Releasing to production: merging a pull request from `main` into `prod`, or anything else that puts code live. Only the owner creates or updates the production branch and handles live rollback.

## Safety rules

- Never touch an existing Cloudflare database. Never change any real database.
- Show the owner what will change and ask before deleting, overwriting or renaming anyone's files.
- Outside the repository and the authorised run folder, change files only when the step specifies it and the owner has agreed. Ask for approval one step at a time for machine settings, installs and kit updates. Workers remain restricted to their task and their own temporary files.
- Never store a secret in this repo: no passwords, keys or tokens. Record where the secret lives.
- Keep installed hooks, plugins and managed settings active. Never use `sudo`. Get the owner's approval for changes outside the repository or the run's state folder. Use Orca orchestration to message other agents.
- The owner decides what client data may be used. Use only what the work needs within that approval (decision 49). Client repos stay read-only.
- Pull requests are the normal route into `main` because CI runs there. Direct pushes to `main` are allowed. The coordinator runs `merge-check.sh` before every merge and uses a merge commit with `--match-head-commit <full sha>` once at least one GitHub check succeeds on that head and every other check succeeds or is skipped. The owner handles anything the merge check routes to them. The building agent runs its own reviews before the pull request, and the owner or coordinator can request more. No review authorizes a merge. Only the bound coordinator merges into `main`. Route forks, other targets and flagged workflows to the owner. No coordinator-started review, PASS comment, trial merge or fixed repair limit applies.
- Workers and coordinators may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy. Never change a real database. Never force-push or rewrite shared history.
- If a command fails twice with the same error, stop, write a handoff note, and report what you tried.

## Operating limits

- If IT restrictions block an install or VPN prompt on this Mac, stop and report it.
- For an approved second Mac use Tailscale Personal under decision 14. The owner controls access, hosting and any move to another account.
- Claude Code and Codex workers follow the same rules (decisions 113 and 115). Usage follows decision 53. Claude extra usage is off without owner approval. With approval, spend at most each authorised account limit, less the coordinator's USD 25 reserve. Codex credits are never spent. Use gstack as shipped.
- Keep gstack v1.107.0.0 unmodified. Select core, design and build-check with `./setup --pack` and `--include`. Keep telemetry, automatic update checks, second-model reviews and deployment tools off.
- Every repo has two branches that last: `main`, where work is merged and checked but not live, and `prod`, which is what goes live. New repos start this way. Agents merge into `main`; only a person releases to `prod` (decision 23).
- After a kit merge follow [the coordinator update procedure](skills/coordinate/2026-12-12-coordinator-session.md#the-kit-update-after-a-merge). After owner approval use `setup-mac update` for the installed kit. Leave bots unchanged. Let running workers finish on their current rules. Restart before taking new work.

Verify uncertain behaviour before relying on it. For new setups the coordinator role belongs to one requested project bot in private Home (decision 121). Follow [project-bot](skills/project-bot/SKILL.md) for identity, read-only learning and review before saving. Only a verified bound Home with installed support may use /coordinate to start workers or merge. Otherwise leave new management pending. Preserve legacy runs, schedules and bots under the incumbent until an owner-requested, verified handover. Never start a parallel manager. Keep shared notes to routes, priorities and request IDs. Keep client facts, files and logins private to the project.

## Branches and pull requests

- One branch and one pull request per task. Include the task changes, brief and close-out together.
- Small fixes the owner requests between tasks can accompany the current pull request only within the approved scope rules.
- Every commit's first line says what changed. The body says why, in one or two lines. Never "update", "fix" or "wip" on their own.

## File conventions

- New files are named `YYYY-MM-DD-descriptive-name`. Files a tool requires by name keep that name: `CLAUDE.md`, `README.md`, `SKILL.md`, `SOUL.md`, `MEMORY.md`, `hooks/pre-push`, and the Ledger's files: `.ledger/ledger.json`, `KIT-CONTRACT.md`, `KIT_OPEN_ITEMS.md`, `KIT_VARIANCE_LOG.md`, `docs/KIT_BUILD_STATUS.md`, `docs/bugs/bugs_log.md`, `docs/testing/testing_procedure.md`, and the briefs and close-outs under `docs/briefs/`.
- In the close-out record completion date, verification and any remaining checks. For setup tasks name the `zeroe-agentic` command that will automate the step.
- The repo is the source of truth. Sync Confluence after merges only for projects the owner has configured in their profile.
- When work needs to continue in another session, run the handoff skill in `skills/handoff/SKILL.md`.
- Create `handoffs/` only when a task needs a note. Coordinator restart notes stay in the private run folder.
- At the end of a task, list every file created or changed, with its location.

## Project Ledger — rules of engagement

This project is tracked with the **Zeroe edition of Project Ledger** (`/zeroe-ledger`).
Before doing any work, read the Contract at `KIT-CONTRACT.md` — the binding rules
of engagement for this repo. The load-bearing ones:

- **Stop on uncertainty, unless autonomy is on.** If you lose context, are missing
  information, or are unsure of intent, stop and ask the operator: the coordinator for a
  worker, the person outside the loop. In the Zeroe loop autonomy is on: decide, and log
  the decision in your brief or close-out (decision 32). Never proceed on a silent guess.
- **No irreversible action without a human "yes."** Never delete or destroy servers,
  databases, or files, never force-push or rewrite shared history, and never take any
  irreversible action without an explicit, in-the-moment human confirmation. Autonomy
  never lifts this.
- **Senior-engineer bar.** Hold all work to a senior engineer's standard: the
  architecture stays coherent, and status labels stay honest — uncertain is marked
  uncertain, never optimistic.
- **Ground in current docs.** For third-party APIs/SDKs or high-stakes flows (auth,
  billing, migrations, deploys), verify against current primary docs before acting —
  don't code from memory; name the source.

Work happens in sessions, one per task. The coordinator reserves the session number and
names the branch `session-NN-<item>-<slug>`. On that branch, `/zeroe-ledger open` writes
the brief before work and `/zeroe-ledger close` writes the close-out before the pull
request; a session touches no shared Ledger file. At batch end or daily, `/zeroe-ledger
reconcile` updates the scoreboard, the open items and the variance log, and only then is
the work `Current`. The scoreboard (`docs/KIT_BUILD_STATUS.md`) is the source of
truth for "where are we." See the [kit guide](docs/guide/2026-12-12-kit-guide.md#the-project-ledger) for the full Ledger layout.
