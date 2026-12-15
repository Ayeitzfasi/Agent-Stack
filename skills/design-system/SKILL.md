---
name: design-system
description: Use, create or update a design system from Zeroe's design system library, the named set of tokens and components every screen in a project must come from. Use when someone says "which design system does this project use", "load the design system before I build this screen", "what rules pin the look here", "make a design system out of this repo's tokens and components", "turn this Claude artifact into a design system for the library" or "change this token in our design system". Use before a worker builds a screen in a project with a `Design system:` line, and when someone types /design-system. Not for a design file for a new product's look (gstack's /design-consultation), not for a visual check of a live site (gstack's /design-review), not for designing, building or reviewing a screen itself (super-designer's own modes), and not for Zeroe's brand tokens in Figma or shadcn code (the zeroe-design-system plugin's skills).
argument-hint: "use | create <source> <name> | update <name> | short"
---
# /design-system

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/design-system/SKILL.md`).

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `use` | In a project: name its design system, load it, say which rules pin the look. |
| `create <source> <name>` | Pull the tokens and components out of a repo folder or a Claude artifact into a new design system folder, then a pull request on the library. |
| `update <name>` | Change what the person asked in one design system's folder only, then a pull request on the library. |
| `short` | Same result, tables only, no teaching. |

Plain words work too: "which design system does this use" is `use`; "make a design system from this repo" is `create`; "change the primary colour in zeroe-agent-ui" is `update`.

A **design system** is a named set of design tokens (the colours, sizes, spacing and fonts, each with a name) and components (buttons, cards, tables) that every screen in a project is built from, so screens look the same and nobody invents a colour. The **library** is one repo, `zeroe-design-systems`, with one folder per design system. It is the original; a copy in a Claude artifact or in a project is a copy (the owner, 13 Dec 2026). The owner merges every change to it.

`short` (decision 88): the same steps and stops, tables only.

## Where it sits

The look is chosen per project (decision 86): the `zeroe-design-system` system for Zeroe products, otherwise the project's own `DESIGN.md` from gstack's `/design-consultation`. super-designer is always the method. The choice is written on the project's `Design system:` line in `CLAUDE.md`, which `/new-project` and `/adopt-repo` write. This skill is the step between that line and the screen: it loads the system a worker builds from. Creating or updating a system happens when the owner asks, not in every task.

| Not this skill | Use instead |
|---|---|
| A design file for a new product's look | gstack `/design-consultation` |
| A visual check of a live site | gstack `/design-review` |
| Designing, building or reviewing a screen | super-designer (Build, Ship gate, Review) |
| Zeroe brand tokens in Figma or shadcn code | the zeroe-design-system plugin's skills |
| A design review of a pull request | the `design-reviewer` agent |

## Where the library is

The person's profile names it, in the setting `design_library`:

```sh
python3 -I "${KIT}/skills/coordinate/2026-12-11-profile.py" get design_library
```

The value is `{"repo": "<owner>/<name>", "folder": "<local folder>"}`: the library's repo on GitHub and its checkout on this Mac.

**Not set** means any of these: it prints nothing (what `get` prints, with exit 0, when the profile has no `design_library` or the reader refused a malformed one), there is no shell to run it, or the value lacks `repo` or `folder`. **Not on GitHub yet** means `gh repo view <repo>` fails, or the folder has no `origin` remote. Either way:

- `use` still works from the project's own copy (below).
- `create` and `update` stop before the pull request. They say so in one line, and name the one step that is the owner's: **the owner creates the library repo on GitHub and pushes its `main` and `prod`**, then sets the profile's `design_library`. The reply always names the needs-you item that tracks this step, `owner-step:<kit repo>:design-library-repo` (`<kit repo>` is the kit's own `<owner>/<name>`), so the coordinator keeps it on the owner's list.

Never create the GitHub repo. Use a task branch for the library pull request. Never push `prod`. Never merge: the owner merges design system changes.

## What a design system folder holds

One folder per system, `<system name>/` at the top of the library, in the shape Zeroe Agent UI already uses:

| Path | What it holds |
|---|---|
| `GUIDE.md` | When to use the system, its principles, how screens are laid out, its spacing rules and copy rules |
| `tokens/` | The tokens, one file per kind (colour, type, spacing, radius, shadow), each with a name and a value |
| `components/` | One file per component: what it is for, its parts, its states, the tokens it uses |
| `checks/` | The spacing check (a script that measures spacing on the running app's real screens) and the copy check (a scan of the screens' words against the copy rules) |
| `SOURCE.md` | Where it came from (a repo folder at a commit, or a Claude artifact's link), on what date, by which session, and what was left out |

Each design system ships with its spacing rules and copy rules, and a check for each that runs on real screens. Those checks live in the system's `checks/` folder. This skill points at them; it does not write them. A system with no `checks/` yet is said so plainly, and the gap goes into the pull request description as an open item.

## Job: use

In a project, before a screen is built.

1. **Read the line.** Find `Design system:` in the project's `CLAUDE.md` (or `.claude/CLAUDE.md`, or `AGENTS.md`). It names the system and where it lives: a library folder name, the project's own copy (often `design-system/`), or a `DESIGN.md`.
2. **No line?** Ask which system, once, with the choices: a system in the library (list its folders if the library folder is readable), the project's own `DESIGN.md`, or none yet (then gstack `/design-consultation` first). In the loop, a worker does not ask a person: it asks its coordinator with orchestration `ask`. Then write the line as `/adopt-repo`'s Step 3 does: add it at the end of `CLAUDE.md` under its own heading, as `Design system: <name>, in <where it lives>`, with the line `Screens are built and reviewed with super-designer (decision 35).`, and never change a line already there. It is a change to the project's rules file, so it goes on a branch and through a pull request, like any other.
3. **Load it.** Read the system's `GUIDE.md`, its `tokens/` and the `components/` the screen needs. Read the project's own copy when the line points there; otherwise the library folder. When both exist and differ, say so and use the one the line names.
4. **Say what pins the look**, as a table, every time:

| Rule | What it means |
|---|---|
| Only the system's tokens and components | Every colour, size, space, radius and font comes from `tokens/`; every part from `components/` |
| Never a typed value | No colour, size or font written by hand in the code (no `#1a73e8`, no `14px`, no font name outside the tokens) |
| super-designer on every screen | Build mode builds it, with no alternative directions |
| The Ship gate is the design check | super-designer's Ship gate, plus the system's spacing and copy checks in `checks/` where they exist, must pass before the pull request |

Name the system by its name in the reply. If something the screen needs is not in the system, say so and stop for that part: a missing token or component is an `update` for the owner to agree, not something to invent in the project.

## Job: create

From a repo folder or a Claude artifact the person names, into a new system folder.

1. **Check the library** (above). Not set or not on GitHub: say so now, before any work, and say that the pull request will not be opened. If no library folder is known either, write nothing: list what would be pulled (the tokens by kind and the components by name) and stop.
2. **Read the source.** A repo folder: its token files (CSS variables, a Tailwind or theme config, a tokens JSON) and its components. A Claude artifact: read it with the Artifact tool's `read` action. Read only; never change the source.
3. **Leave out what is not the system's.** No client logos, client names or sample records go into the library (decision 49). Replace them with made-up ones or drop them, and list what was dropped in `SOURCE.md`. A client's own brand system stays in that client's project, where decision 49 lets it be used; it does not go into the library.
4. **Write the folder** `<system name>/` in the library checkout, on a new branch `ds-create-<system name>` made from `origin/main`: `GUIDE.md`, `tokens/`, `components/` and `SOURCE.md` (where it came from, at which commit or link, today's date). Do not write `checks/`; say in the pull request that the spacing and copy checks are still to come. Use the Write tool.
5. **The pull request.** Commit with explicit paths, push the task branch, and open it with `gh pr create --base main` on the library repo. The description lists the folder, the source, what was left out, and the missing checks. Then stop: the owner merges it.

## Job: update

1. **Check the library** (above), with the same stop before the pull request.
2. **Change only what was asked**, in `<system name>/` only, on a new branch `ds-update-<system name>-<short slug>` from `origin/main`. Add a line to its `SOURCE.md`: the date and what changed. Touch no other system's folder and no file outside it.
3. **Check the diff.** `git diff --name-only origin/main...HEAD` lists only paths under `<system name>/`. If it lists anything else, take that out before going on.
4. **The pull request**, as in create: push the branch, `gh pr create --base main`, the change in plain words, then stop for the owner.

## Rules

- The library is the original; artifacts and project copies follow it.
- Never create the library's GitHub repo, never push `prod`, never merge.
- No client logos, client names or sample records in the library (decision 49).
- One system per pull request; an update touches that system's folder only.
- Never invent a token or component in a project to fill a gap: say so, and it becomes an update.
