# Coordinate: the loop modes

A reference file of the coordinate skill (`SKILL.md` beside it), read only when a run is set up and when a person switches its mode. It is not a skill. Every round reads the mode's values from the state, as `SKILL.md`'s step d says; this file says what each mode does.

## The two modes (decision 103)

`settings.loop_mode` in the run's state is `fast` (the default) or `thorough`. The person picks it at setup (`/new-project`, `/adopt-repo`, the profile's `loop.mode`) and changes it with `python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py set-mode <run id> fast|thorough`, which writes the mode and all of its values at once. Read the values from the state, never a fixed number:

| | fast (default) | thorough |
|---|---|---|
| When a requested review can start | beside CI (`review_beside_ci` true) | after CI passes |
| Requested review effort | medium | high |
| Review bar | decision 99's good-enough bar | the strict bar |
| Ledger brief and close-out | the short templates | the short templates plus the full sections (scope and constraints; the arc, review pass and what's next) |

In either mode, workers stop at the pull request. The coordinator merges after green CI and merge-check. In step d.3, green requires at least one success on the same head and only successes or skips. Log skipped checks by name. Reviews run only on request. Production stays with the owner.
