---
name: zeroe-start
description: Welcome a new user of Codex or Claude Code, check the installed kit and show one next step. Use for /zeroe-start, "I'm new here" or "what should I do first?".
argument-hint: "check | tour | practice | next | short"
---
# /zeroe-start

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/zeroe-start/SKILL.md`).

Greet the person in one sentence. The kit runs small tasks in Orca through checked pull requests. In Codex select a named skill with `/skills` or `$zeroe-agentic:<name>`. In Claude use `/zeroe-agentic:<name>`.

With no option, run the Step 2 check silently. Name the detected tools and give just **one next step**. Show the first missing row's fix, or start `setup-mac` when they ask to continue. For a requested manager follow [Project bot Home](../setup-mac/SKILL.md#project-bot-home). Suggest work only in the verified bound Home when the installed `/coordinate` supports it. Skip the tour and practice unless requested.

Read tables for the options below from `${KIT}/docs/guide/2026-12-12-kit-guide.md`.

## Options

With an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| (none) | Welcome, detection and one next step. |
| `check` | Step 2 only: the check of this Mac. |
| `tour` | Steps 1, 3 and 6: what the kit is, how the loop works, what stays yours. Nothing is checked or made. |
| `practice` | Step 4 only: the practice run. |
| `next` | Step 5 only: which command to use next. |
| `short` | Steps 2, 5 and 6 as tables only: no teaching text, no questions, no practice run. |

## How it talks

- One table per step, from the guide. Before a table, at most two short sentences in plain words, unless the option is `short`.
- `short` prints only tables: the Mac check's table, "Which one do I use" and "What always stays yours". No sentence before, between or after them.
- Explain a word the first time it appears, with the guide's "Words used here" table (show it once, in step 1).
- Ask one question at a time and wait for the answer. In the loop only the verified manager asks, once on the project item.

## The steps

### Step 1: what this is

Show the guide's **Words used here** and **Who does what**. Say in one sentence that the person sits on top: they decide, sign in and release; the kit does the rest.

### Step 2: a check of this Mac

Run the read-only helper:

```sh
python3 -I "${KIT}/skills/zeroe-start/2026-12-12-mac-check.py"
```

Show the table for `check` or `short`. It reports each detected tool and its kit version, Orca, GitHub sign-in and git. A Codex version of `local` has no verified commit. For `check` only, run `python3 -I "$KIT/skills/setup-mac/2026-12-15-update-kit.py" --hint` and append its one line if it prints one. Stop here for `check`.

### Step 3: how the loop works

Show the guide's **How the loop works**. Then say in one sentence that a person never has to use the loop: working hands-on in either tool is the default, and the loop is there when they want work built while they do something else.

### Step 4: the practice run (optional, recommended)

Offer to try a private project with `setup-mac` or reuse their existing project. In the verified bound Home, ask for a one-line README description only with explicit work approval. Show the pull request and checks. Without Home loop support, offer a read-only `/project-bot prove` if installed, otherwise check `/skills`. Never start another manager. Skip if they decline. No profile, connector or release is needed.

### Step 5: your next move

Show the guide's **Which one do I use** and **Every kit command**. Ask what they want to do first and hand over to that command. Do not start the loop for them.

### Step 6: what stays yours

Show the guide's **What always stays yours**. End there.

## When it has run

At the end of any run (every option, `short` included), write the marker that turns off the session-start suggestion on this Mac:

```sh
mkdir -p -m 700 "${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}" && touch "${ZEROE_AGENTIC_DIR:-$HOME/.zeroe-agentic}/zeroe-start-done"
```

Claude and legacy Codex read it through the session-start hook (`hooks/2026-12-06-core-rules.sh`). Skills-only Codex relies on the first-use instruction in the written rules. Deleting the file brings the suggestion back.

## Rules

- Read-only except where a step says otherwise: the practice task, after the person's yes, and the marker.
- Prefer pull requests for CI. Direct pushes to `main` are allowed. Workers and coordinators may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy. Never sign in for the person.
- If something is unknown, say "I don't know" and how to find out.
