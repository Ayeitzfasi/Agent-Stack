---
name: secure-build
argument-hint: "<area> | areas | short"
description: Build to the security rules from the start, before a worker writes code. It loads the project PRD's "Security and data" answers and the control map's rules for the areas the task touches (secrets, access, input, encryption, logs, dependencies, environments, change management, retention, backups, incidents), and the worker builds to them. Use when someone asks "what security rules apply to this task", "build this securely" or "which controls does this change touch". Use before writing code in any project, together with house-conventions. Not a review of a finished change (that is the security reviewer), and not for writing the PRD's section itself (the discovery skill and the PRD template do that).
---
# Secure build

Set `KIT` in each command to the absolute folder two levels above this skill’s directory (`$KIT/skills/secure-build/SKILL.md`).

## Options

Run bare, or with an option this skill does not know, it shows this table and asks which.

| Option | What it does |
|---|---|
| `<area>` | Load one area's rules from the control map, by its heading, such as `secrets`. |
| `areas` | List the control map's areas and say which the task touches. |
| `short` | Same result, tables only, no teaching. |

This skill does not hold the rules. They live in one place, the control map, so the PRD, the build and the review read the same rules (decision 25). Read them there; never write them from memory.

## Where the rules are

1. **The control map**: `docs/2026-12-13-security-control-map.md`. In the kit's own repo, read the repo's copy. In a project repo, read the installed kit's copy at `${KIT}/docs/2026-12-13-security-control-map.md`. If the map cannot be read, stop and ask; do not build from memory.
2. **The PRD's "Security and data" section**: the project's answers for this work (what data, how sensitive, where it lives, who can see it, how people sign in, where secrets live, retention, third parties, logs, the client's rules). The PRD is the file the `Where the PRD lives` line of the project's `CLAUDE.md` names, or the spec the task names.
3. **The client's own rules**: `docs/client/rules.md` in the client facts home. They sit on top of the map: where a client rule is stricter, it wins. A client rule never loosens a map rule.

## Before writing code

1. Read the PRD's "Security and data" section. If the PRD has no such section, or a line still holds a `<<...>>` marker, stop. In the loop, ask the coordinator through Orca orchestration `ask`; outside it, ask the person. Never guess an answer, and never treat a missing line as "none". A written "none" is an answer.
2. Pick the areas the task touches from the map's numbered sections: for example a new route touches access and least privilege and input handling; a new table touches data retention and deletion and backups; a new package touches dependencies; a log line touches audit logs. When unsure whether an area applies, read it.
3. Read each of those areas' **Rules** in the map, and the client's rules in `docs/client/rules.md` when the project has a client.
4. Build to them. Where the PRD's answer and a rule meet (for example the retention period, or which service holds the data), use the PRD's answer.
5. Use “Build to the standards” in [the worker rules](../../bots/2026-12-06-worker-rules.md) for the check and evidence. Include only the controls this task touches in that table.

## When something does not fit

- A rule the task cannot meet, or a PRD answer that contradicts a rule: do not work around it. Ask (orchestration `ask` in the loop) and say which area and rule, counted in order within the area's **Rules** list, as `secrets, rule 1`.
- A secret, client data in the wrong place or an unknown access found while working: stop and report it at once, as the map's incident reporting area says.
