# Coordinate: Mac-wide limits, the pause and the merge freeze

A reference file of the coordinate skill (`SKILL.md` beside it), read when a person asks to pause or start the loop or to freeze or unfreeze merges, when `start-check` or `ready` holds a start, or when a release freeze is set. It is not a skill. The step order stays the skill's. Built in the plan task "Mac-wide limits, a pause switch and a merge freeze" (KIT-147; decisions 41, 59 and 62).

The state helper is `python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py`, written out in full as `SKILL.md` says.

# Plain words and the commands they map to

| A person says | The coordinator runs | What it changes |
|---|---|---|
| "pause the loop" | `pause <run id>` | `settings.paused` (`by`, `since`). Nothing new starts: no queued task, no fix round, no restart. Running workers finish at their pull request; CI and merges go on. |
| "start the loop" | `unpause <run id>` | clears `settings.paused`. The next round starts queued work. |
| "freeze merges" | `freeze <run id> --by release` | adds a release freeze to `settings.freeze_merges`. Rounds still check CI but merge nothing. |
| "unfreeze merges" | `unfreeze <run id> --by release` | lifts the release freeze only. |

Each is for one run (one project). When the person names no project and the Mac has more than one run, ask which; outside a round, the coordinator's session runs these, never a worker. Log each in the run's `decisions.md` with who asked and when.

A release freeze may name the release's pull request or run with `--url` (a pull request or an Actions run of the run's repo); nothing else is accepted.

# Freezes stack

`settings.freeze_merges` keeps the first holder's `by`, `since`, `url` and `sha` at its top level and every other holder in `also`. A second `freeze` by another `by` is added; the same `by` again changes nothing. `unfreeze --by <name>` lifts only that name's freeze, and refuses (exit 3) when only others hold one. Merges stay frozen while any freeze is left. `freeze-check` names every holder.

- A red `main` adds `main-red` even under a release freeze (the precheck says "not frozen by main-red"), and queues "fix main" as `2026-12-12-coordinate-rare-cases.md` says. Under a `main-red` freeze alone the "fix main" pull request may merge; under a release freeze it waits too.
- A green `main` lifts only `main-red`. A release freeze stays until "unfreeze merges".
- A pull request that passes while frozen is set `frozen`, its workers released, and step e merges it in the first round after `freeze-check` exits 0, after checking CI and merge-check again on the current head.

# Before any worker start: `start-check`

`start-check <run id>` exits 0 when one worker may start and 3 when not, with one plain line saying why. `ready` runs the same gate for queued tasks, then step g checks again just before each launch; run `start-check` before a fix round's start (step d) and before a usage-stopped worker's restart (step g). On exit 3, start nothing, keep the fix spec in `outbox/` (as for a usage `hold`), and copy the line into the round log's "Skipped".

It holds the start when:

- the run is **paused**;
- the owner's **Mac-wide cap** is reached: `mac_max_workers` in `${ZEROE_AGENTIC_DIR:-~/.zeroe-agentic}/settings.json`, counted over the workers building (`running` or `usage-stopped`) in every run's `state.json` on this Mac, plus one per live review lock younger than two hours. No cap by default (the owner's rule, 12 Dec 2026);
- **free memory** is below the floor: `memory_floor_percent` in the same file, 20 by default, 0 for off. It reads `memory_pressure -Q` on macOS and `/proc/meminfo` elsewhere. Memory that cannot be read, or a settings file that cannot be read or holds a bad value, holds the start too.

Otherwise start disjoint tasks together, up to the free slots in the run and on this Mac. Record each launch before checking memory and capacity for the next. The precheck does not wake a round for queued tasks the gate holds; it says why on stderr.
