---
name: needs-you
argument-hint: "list | done <id> | summary | short"
description: Show what is waiting on the person, route owner actions to the orchestrator, and write the morning summary of what happened overnight. Use when the person asks "what needs me", "is anything waiting on me", "what happened overnight", "morning summary" or types /needs-you. It keeps the one list of what needs the person. Use in every coordinator round, and whenever something goes to the person (a pull request for them to merge, a release, a decision the project manager logged, a failure, a step only they can do).
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `list` | Show what needs you now. |
| `done <id>` | Close one item. |
| `summary` | Write the morning summary. |
| `short` | Same result, tables only, no teaching. |

The person does not sit and watch the loop. Under decision 32 the project manager decides most questions itself, so what is left for the person is short. This skill keeps the loop's local list and prepares one morning summary. Only the orchestrator notifies the owner (decision 118).

Two words used here:
- **The list**: a file outside any repo, `~/.zeroe-agentic/needs-you.jsonl`. Each line is one event: an item added, an item closed, a legacy alert record or a summary written. Nothing is ever rewritten, like a logbook. If `ZEROE_AGENTIC_DIR` is set, the folder is there instead.
- **Blocking** means work cannot continue until the problem is resolved. A failure the loop cannot get past is always blocking. A pull request for the person is blocking only if other tasks wait on it.

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/needs-you/SKILL.md`).

The script is `${KIT}/skills/needs-you/2026-12-06-needs-you.py`. Run it with `python3 -I`. Below it is called `needs-you`.

# Which items to add, and when

Add an item the moment the thing happens, in the round that sees it. Give it an id that stays the same for the same thing, so adding it again in a later round changes nothing.

This table is the one list of kinds and ids, for the coordinator's session and for `/coordinate` rounds alike; the coordinate skill's step i follows it and keeps no copy. The step named in brackets is the coordinate skill's step that raises the item.

| When | Kind | Id | Blocking? |
|---|---|---|---|
| Merge-check sends the pull request to the owner, or an unbound round leaves it for the coordinator. Include the link and reason. | `merge-rules-pr` | `pr:<owner/name>#<number>` | Only if a queued task waits on it: add `--blocking` |
| A release is ready (step d). Include its PR link. The orchestrator puts the link on the item. Close it when merged or closed. | `release` | `release:<owner/name>:<number>` | No |
| The project manager decides a question and logs it (decision 32) | `decision` | `decision:<owner/name>:<Ledger id, such as OQ-4>`; for a decision in a round's step c, `decision:<owner/name>:<run id>-<message id>` | No |
| A worker is stuck, checks cannot run, or the loop cannot resolve a start, merge or clean-up failure. A fix count alone never stops work. | `failure` | `failure:<owner/name>:<task id>` | Always |
| A red `main` (step a): merges are frozen until it is green | `failure` | `main-red:<owner/name>:<sha>` | Always |
| A PRD marked Ready whose path has a character outside `[A-Za-z0-9._/-]`, or a task file the state helper would not queue (step g) | `failure` | `failure:<owner/name>:prd-path-<n>`, `failure:<owner/name>:task-file-<stem>-<NNN>` | Always |
| A step only the person can do (`CLAUDE.md`, "Steps only the owner can do"): a sign-in, a macOS prompt, a `sudo` password, an Orca or Tailscale setting, a permission, a closed pull request, anything only the owner can do | `owner-step` | `owner-step:<short name>` | Only if work waits on it: add `--blocking` |
| A NOT READY PRD that still needs an owner-only step after the coordinator decides and logs product and build questions (steps c and d.1) | `owner-step` | `owner-step:<owner/name>:prd-not-ready-<stem>` | Always |
| Sessions a restart cut off (step a, the kit's own run only) | `owner-step` | `owner-step:restore-sessions:<item.key>`, as restore-sessions `--json` gives it; a new cut-off gets a new key, and step a closes the older item | No |
| The kit behind its install source (step i, the kit's own run only): `2026-12-13-kit-version.py check` exits 4 | `owner-step` | `owner-step:<owner/name>:kit-behind-<head12>`, once per source head; the coordinator's session updates the kit, then closes it with `done` once `kit-version.py check` says `kit current` | No |
| A Confluence sync a round could not run (step d) | `owner-step` | `owner-step:<owner/name>:confluence-sync-<number>`; the coordinator's session works through every open one at its next turn: it runs the sync, then closes it with `done` | No |
| The usage script's items (step a): a failed usage read (`failure`); Claude at 100% on credits, or its extra usage not readable (`owner-step`); Claude's credits within the USD 25 reserve (`owner-step`, blocking); Codex at 100% (`owner-step`) | as `needs_you` gives it | as `needs_you` gives it: `usage:read-failed:<date>`, `usage:claude-extra-usage:<date>`, `usage:claude-credits-reserve:<date>`, `usage:codex-limit:<date>` | As `needs_you` gives it |

Put the pull request, issue or Ledger entry in `--link` when there is one. Titles are one line, at most 200 characters, in plain words: what the person would act on. Never put a secret, a client name or client content in a title.

```sh
needs-you add --id "pr:example-org/example-repo#31" --repo example-org/example-repo --kind merge-rules-pr \
  --title "PR 31 needs the owner because it changes a deploy job" --link "https://github.com/example-org/example-repo/pull/31"
needs-you add --id "decision:example-org/example-repo:OQ-4" --repo example-org/example-repo --kind decision \
  --title "OQ-4: store holds in SQLite, decided by the project manager"
needs-you add --id "failure:example-org/app:task_ab12" --repo example-org/app --kind failure \
  --title "Booking export: CI could not run"
```

Close an item with `needs-you done --id <id>` once it is dealt with: the pull request is merged or closed, the release is out, the step is done, the failure is fixed. Decision items close by themselves once a morning summary has shown them. An id is never reused: if the same thing happens again later, give it a new id, for example with the date.

# One question on the Orca item

On either tool the list is a record. Check whether the owner actually needs to act on a blocker. Workers report to the coordinator. The coordinator resolves what it can, reports progress and any remaining owner action to the orchestrator with its request id and exact steps, and never contacts the owner directly. The legacy `alert` command is unused. Never send a phone push or request Remote Control in the loop.

Only the orchestrator follows [Ask once on the item](../../bots/orchestrator/SOUL.md#ask-once-on-the-item-decision-118). Reuse the project's item, comment for progress and use **Needs you** only for a real owner action. Include where to go and what to press. Never repeat the question in chat. Confirm the item is back in progress after the reply and close the local entry when resolved.

# The morning summary

The orchestrator alone runs this in its private Home Chat after 7:00 local time, once a day. A coordinator contributes its project’s notices and decisions. It never consumes the Mac's summary. `needs-you due` says `due` (exit 0) or `not due` (exit 1) with no model call, so a round's precheck can use it. It looks at when the last saved summary was made: one saved before 7:00 does not count as the morning summary. The person can also ask for it at any time.

1. In that chat after a due result run `needs-you summary --open-items <approved Ledger open-items file>`. For client projects the coordinator keeps source files local and supplies only safe item references. Never pass client files to the shared bot. Add `--repo <owner/name>` for every repo the loop merged into since the last summary that has no item on the list. It prints the summary, marks the time so the next summary starts there, closes the decision items it showed, and saves a copy to `~/.zeroe-agentic/summaries/YYYY-MM-DD.md` (`YYYY-MM-DD-HHMM.md` if that day already has one). It asks `gh` before it changes anything, so a failure part-way changes nothing. If it says the copy was not saved, show the printed text and do not run it again.
2. When the person asks during the day: `needs-you summary --preview`. It prints the summary and changes nothing. Add `--since <ISO time>` for a different start.
3. Link to outstanding Orca items without repeating questions or triggering another notification. Keep client facts in the project. Only use summaries and references cleared for the shared bot.

What it holds, in this order, short:
1. **Needs you**: the open items that are not decisions or failures, oldest first, each with its link, its kind and "blocking" when it blocks. Under each, "Holds up:" names the queued tasks waiting on it, or says nothing in the queue is (G46). A task waits on an item when its queue file's `depends_on:` names the item's link, or, for a pull request item (`pr:<owner/name>#<number>`), that pull request's URL. The queue files are read with the coordinate skill's own parser, the one `ready` uses; tasks already in `queue/started/` hold nothing up. `depends_on:` takes pull request URLs only, so an owner step with no pull request shows "nothing in the queue".
2. **Merged**: each pull request merged since the last summary, with its link and its checks' result (passed, failed, not finished, or no checks). It asks `gh pr list --state merged` only for repos with an open item, or an item added or closed since the last summary, plus each `--repo`. A repo `gh` cannot read is named, not skipped in silence.
3. **Decisions the project manager made**: the open decision items, and entries in the Open part of each `--open-items` file marked "decided by the project manager" or "decided by the coordinator". An entry already shown as an item is not listed twice.
4. **Failed or stuck**: the open failure items.
   **Person checks**: for each `--person-checks <file>` (a project's `docs/person-checks.md`, from the starter template), one line: the project, its open checks, and how many block a release, naming up to three of those. A check is open while its Done cell is empty. Only a plain file is read. With no `--person-checks`, this part is left out. Pass only non-client files approved for the shared summary.
   **Gaps in the rounds**: each gap a round logged since the last summary, from `coordinator/<run id>/gaps.jsonl`: a round quiet between its steps for the run's `gap_minutes` (default 30) or more, such as the Mac asleep (G80). The coordinate skill's state helper writes that file; this skill only reads it. With no gap, this part is left out.
5. **Usage**: both plans' usage, Claude's and Codex's (decision 53): each plan's figure (the higher of its session and weekly figures), its band, both windows, its next reset, and its extra usage (off, used up, on with room so credits could be spent, or not readable). It comes from the coordinate skill's usage script (`skills/coordinate/2026-12-08-usage.py read`, which asks `orca account list --json`). A read that fails is named in one line; the summary still goes on. `--usage-from <file>` gives it a stand-in answer instead, for tests. `--usage-line <file>` adds the first line of that file under Usage: the weekly usage-by-role line the coordinator writes with `/usage-report`'s `2026-12-11-usage-by-role.py --weekly-line`. needs-you never reads session logs itself; without the option the section is unchanged.
6. **Runs next**: the queue in the coordinator's state folder, `~/.zeroe-agentic/coordinator/<run id>/`, if there is one. That folder belongs to the coordinate skill; this skill only reads it. With no queue, this part is left out.

Without the script (for example where no shell is allowed), write the summary by hand from the same sources, in the same order and with the same headings. Keep the script's line shapes: each entry is one line that holds its link, never a link on a line of its own. A merged pull request is one line with its repo, its linked number and title, and its checks' result, such as `- example-org/app [#50 Show the timer](https://github.com/example-org/app/pull/50), checks failed`.

# The client update

Once a week each client project gets a short update: what shipped, what comes next, what we need from them, and risks (G47). The starter project's template is `docs/2026-12-13-client-update.md`. The person edits each update and sends it. **No agent sends anything to a client**, by any channel: the loop only drafts.

- **The weekly item.** In the morning round, for each client project, run `needs-you client-update-weekly --repo <owner/name>`. When no item for that project was added in the last 7 days, it adds the owner-step item "Client update draft ready to edit and send", id `owner-step:client-update:<owner/name>:<ISO year>-W<week>`, so it is never added twice in a week. It prints `added` (exit 0) or `not due` (exit 1). The last draft's date is kept in the list itself: it is that item's add time, so there is no other file.
- **The draft.** When the person picks up the item, the project's coordinator runs `needs-you client-update --repo <the project's folder>` (add `--since <YYYY-MM-DD>` for a start other than 7 days ago) and keeps the draft in the project. Give the orchestrator only its reference. It only reads. What shipped comes from the project's `CHANGELOG.md` entries dated since then and from the newest Ledger digest; the other sections are prompts for the person to fill.
- **Internal terms.** The draft is then scanned for words that must not reach a client: worker, round, reviewer, coordinator, Ledger, session, pull request, PR, merge, CI, `KIT-` and "decision" with a number (whole words, any case; the one list is `INTERNAL_TERMS` in the script). Each line holding one is printed with its number, and the command exits 2, so a draft with jargon never looks ready. `needs-you client-update --scan <file>` checks the edited text the same way before the person sends it.
- Close the item with `done` once the person says the update is sent, or that they skip this week.

# Other commands

- `needs-you list` shows the open items, oldest first, grouped by kind: failures, pull requests to merge, releases, owner steps, decisions. `--json` gives them as JSON.
- Bad input is refused with a message saying what is wrong, and nothing is written: an unknown kind, a link that does not start with `https://` or holds a space, `(` or `)`, a title that is empty, more than one line or over 200 characters, a repo that is not `owner/name`.
- A damaged line in the list file is skipped, never fatal. It might have a field missing, an unknown kind, or a repo or link that `add` would refuse. `list` and `summary` say in one line how many lines were skipped. If that line shows up, tell the person; do not edit the file.

# For the coordinator

The coordinator uses `add`, `done` and `list`. Only the orchestrator saves a morning summary. The other options are
- `add ... --blocking`: the item holds up the queue. A `failure` is always blocking.
- `due`, in the precheck. Exit 0 means the morning summary is due.
- `summary` also takes `--repo <owner/name>` (repeatable), `--open-items <file>` (repeatable), `--since <ISO time>`, `--preview`, `--usage-from <file>`, `--usage-line <file>` and `--person-checks <file>` (repeatable).
- `ZEROE_AGENTIC_DIR` moves the folder, the same variable the session register and `restore-sessions` use.

# Rules

- The script writes only in `~/.zeroe-agentic/` (or `ZEROE_AGENTIC_DIR`): the list and `summaries/`. It refuses a file there that is a link. Never write anywhere else for this skill.
- It calls `gh` only to read merged pull requests. It never comments, labels or merges.
- Never read a customer repo's contents for the summary. It works from the list, `gh`'s pull request titles, links and check results, and the Ledger open-items files it is given.
- If the script fails twice with the same error, stop, report the error and what you tried, and write the summary by hand as above.
