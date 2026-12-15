---
name: codebase-overview
argument-hint: "write | refresh | short"
description: Write or refresh a short map of where things live in a project's code. Use when someone says "map out this codebase", "where does everything live in this repo" or "the code map is out of date". The map is docs/CODEMAP.md (folders, entry points, main modules, where each kind of thing lives), so a worker reads the map first and then only the files its task needs. Use at the start of a task in an app project when the map is missing or out of date, after a change that adds, moves or renames folders, entry points or exports, and when someone asks for a code map or codebase overview.
---
## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `write` | Write `docs/CODEMAP.md` when the project has none. |
| `refresh` | Bring an existing map up to date. |
| `short` | Same result, tables only, no teaching. |

This skill keeps one file, `docs/CODEMAP.md`, that tells a worker where things are in an app project. Every file a worker reads stays in its context for the rest of the session, so a worker that opens whole files to find its way spends tokens in step with the size of the repo, not the size of the task (G104). The map lets it go straight to the few files the task needs.

The map is a map, not a copy of the code. It names folders, files and exported names. It never copies a file's contents.

# The helper

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/codebase-overview/SKILL.md`).

The map is written by a script, not by hand, so it is the same every time and costs no tokens to make:

```sh
CODEMAP="${KIT}/skills/codebase-overview/2026-12-12-codemap.py"
python3 -I "$CODEMAP" .          # write or refresh docs/CODEMAP.md in this repo
python3 -I "$CODEMAP" --check .  # exit 0 if the map is current, 1 if missing or out of date
```



It reads file names from `git ls-files` (tracked files and new files that git does not ignore), so `node_modules`, build output and anything in `.gitignore` stay out. In a folder that is not a git checkout it walks the folder and skips the usual build and package folders. It writes only `docs/CODEMAP.md`, and refuses (exit 2) when `docs/` or the map is a symlink.

The map has five parts:

- **Folders**: the top two levels, with a file count and a short hint for common names.
- **Entry points**: `package.json`'s `main`, `bin` and main scripts, files named `index`, `main`, `server` and the like near the top, Next.js `page`, `layout` and `route` files, CI workflows and deploy files.
- **Main modules**: code files, source folders first, each with its first few exported names. Capped at 40 files.
- **Where each kind of thing lives**: tests, UI components, routes, API handlers, database, shared code, scripts, CI, configuration, documentation.
- **Notes**: a hand-written section between the `codemap:notes` markers. Write there what the lists cannot show, such as "billing code is fragile, ask first". A refresh keeps it.

The output holds no date, so a refresh on unchanged code changes nothing and adds no noise to a pull request.

# When to use it

1. **At the start of a task in an app project**, read `docs/CODEMAP.md` first, then open only the files the task needs. Use the code-navigation (LSP) tools the template turns on to jump to a definition or its callers instead of opening whole files.
2. **If the map is missing**, run the helper and commit `docs/CODEMAP.md` with the task's other changes.
3. **Before you open the pull request**, run the helper with `--check`. If it says out of date (you added, moved or renamed a folder, an entry point or an export), run it again without `--check` and commit the refreshed map in the same pull request. The map is in scope for any task in an app project, like a handoff note.
4. **Keep it short.** Never paste code into the notes. If the map grows past about 150 lines, the repo needs better folders, not a longer map.

The kit's own repo is not an app project. This skill is for the projects made from the starter template.
