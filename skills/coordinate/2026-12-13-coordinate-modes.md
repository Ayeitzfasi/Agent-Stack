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

In either mode, workers stop at the pull request. The coordinator merges after green CI and merge-check. In step d.3, green requires at least one success on the same head and only successes or skips. Log skipped checks by name. Building workers run their own reviews before the pull request in both modes (the switch below). Other reviews run on request. Production stays with the owner.

## The worker reviews switch (decision 122)

`settings.worker_reviews` is `on` (the default) or `off`. On, each building worker runs its own reviews before its pull request, as the worker rules' "Reviews before the pull request" says. Off, it skips them and its pull request says `Reviews: off by setting`. Show it with `python3 -I <plugin root>/skills/coordinate/2026-12-06-round-state.py reviews <run id>` and change it with `reviews <run id> on|off`; any other value is refused and the setting stays. A new run takes `--reviews` at init, else the profile's `loop.workerReviews`, else on; a hands-on session outside a run reads the profile the same way. `ready` and `worker-spec` copy the value into each spec as its `Worker reviews:` line, so a change holds for tasks started afterwards, never for one already running. Requested reviews run whatever the switch says, and the merge rules do not change.
