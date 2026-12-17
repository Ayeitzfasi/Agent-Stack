# SESSION-245 — Building agents run their own reviews — Close-out

**Date:** 2026-12-18 · **Brief:** [`BRIEF-session-245-worker-run-reviews.md`](./BRIEF-session-245-worker-run-reviews.md) · **Branch:** `session-245-kit688-worker-run-reviews`
**Disposition:** **DONE**, not merged yet. The builder now reviews its own change before the pull request, on Claude Code and Codex, with an on and off switch per run.
**PR:** #27 — "Session 245: KIT-688, building agents run their own reviews before the pull request"
**Effort:** not measured: this session cannot see its own token count. Wall-clock times for the review flow are in `docs/testing/2026-12-18-worker-own-reviews.md`.

## What changed
- `bots/2026-12-06-worker-rules.md`: new "Reviews before the pull request" section, the one full statement of the rule (decision 122).
- Core rule 2 and its exact copies (`hooks/2026-12-06-core-rules.sh`, `CLAUDE.md`, `templates/project/CLAUDE.md`, the worker rules, five bot `SOUL.md` files, the two test heredocs): the building agent runs its own reviews before the pull request, and no review authorizes a merge.
- `skills/coordinate/2026-12-06-round-state.py`: `reviews <run> [on|off]`, `init --reviews`, `settings.worker_reviews` (on by default), a `Worker reviews:` line in each worker spec, and a shared `profile_choice` reader.
- `skills/coordinate/2026-12-11-profile.py`: `loop.workerReviews` (on or off, default on).
- `skills/coordinate/SKILL.md`, rare cases, modes, tools and the worker-spec template: read `## Reviews` at worker_done, send a missing section or open blocking finding back to the same worker, never start a second set, and plain-word requests for the switch and requested reviews.
- `agents/*-reviewer.md`: the building agent can call them before the pull request.
- `skills/adopt-repo/SKILL.md`, `skills/fix-dispatch/SKILL.md`: wording for the new rule.
- `docs/2026-12-06-decisions.md`: decision 122 row; 56, 103, 119 and the replacement index adjusted for the reviews part only.
- Docs: the loop doc, kit map, guide, Codex skill map, README, security control map, evals README, both plugin descriptions, the starter README and its PR template (new `## Reviews` section).
- `skills/coordinate/2026-12-06-test-coordinate.sh`: 18 switch tests and 25 wording checks.
- Early draft (owner, 18 Dec 2026): the worker opens its pull request as a draft once its reviewers start and marks it ready after; `skills/coordinate/2026-12-17-home-chat.py` `home-merge` refuses a draft (`isDraft` must be exactly `false`), with `test_draft_is_held`; worker rules, spec template, coordinator step d.1 and d.2, rare cases, guide, decisions row and starter `CLAUDE.md`.
- jscpd ignore markers, with reasons, around three intended word-for-word copies (core-rules hook and its test fixture, `agents/qa-reviewer.md`'s opening).
- `docs/testing/2026-12-18-worker-own-reviews.md`: the timed run, the early draft and the Codex proof.

## Business rules
- Own reviews before the pull request: a building worker runs QA and reuse (plus security and design when they apply) while its tests run, fixes what they find, at most two recheck rounds, and reports under `## Reviews` [`bots/2026-12-06-worker-rules.md`].
- Worker reviews switch: one per-run setting, on by default, set with `/coordinate reviews <run id> on|off` or the profile's `loop.workerReviews`; a change applies to tasks started afterwards [`skills/coordinate/2026-12-06-round-state.py`].
- Coordinator at worker_done: a missing `## Reviews` or an open blocking finding goes back to the same worker, once per finding; a PASS never authorizes a merge [`skills/coordinate/2026-12-12-coordinate-rare-cases.md`].
- Early draft: the worker's pull request is a draft while its own reviews run; `worker_done` only after `gh pr ready`; the coordinator never merges a draft, and `home-merge` refuses one [`bots/2026-12-06-worker-rules.md`, `skills/coordinate/2026-12-17-home-chat.py`].
- Codex reviewers: through the read-only review adapter, never Codex's own subagents [`docs/2026-12-15-codex-skill-map.md`].

## Tests
Before the change (this Mac, on `main`'s code): `hooks/2026-12-12-test-core-rules.sh` 43 passed, 0 failed; `skills/coordinate/2026-12-06-test-coordinate.sh` 1592 OK, 0 FAIL, `All checks passed.`; `hooks/2026-12-06-test-guard.sh` 3455 right, 1 live case skipped. `main`'s last CI run (Checks, run 50029483978 on 29f06eb) passed both long suites.

After the change:
- `hooks/2026-12-12-test-core-rules.sh`: 43 passed, 0 wrong. Last line: `core rules hook: 43 passed, 0 failed`
- `skills/coordinate/2026-12-12-test-profile.sh`: 74 passed, 0 wrong. Last line: `profile setup repo: 74 passed, 0 failed`
- `skills/2026-12-12-test-skill-options.sh`: 110 passed, 0 wrong. Last line: `skill options: 110 passed, 0 failed`
- `skills/adopt-repo/2026-12-12-test-repo-setup-check.sh`: 57 passed, 0 wrong. Last line: `57 passed, 0 failed`
- `skills/setup-mac/2026-12-14-test-bots.sh`: 26 passed, 0 wrong. Last line: `bots: 26 passed, 0 failed`
- `skills/setup-mac/test-codex-hook-safeguards.sh`: 24 tests, 0 wrong. Last line: `OK`
- `skills/setup-mac/2026-12-17-test-safeguards.py`: 24 tests, 0 wrong. Last line: `OK`
- `templates/2026-12-12-test-template-setup.sh`: 57 OK, 0 wrong. Last line: `template-setup: 57 OK, 0 failed`
- `templates/2026-12-06-test-template-release.sh`: 90 PASS, 0 wrong. Last line: `All checks passed.`
- `skills/coordinate/2026-12-07-test-review-pr.sh`: 430 OK, 0 wrong. Last line: `All checks are right.`
- `skills/coordinate/test-home-chat-loop.sh` (after the early draft): 25 tests, 0 wrong, including `test_draft_is_held`. Last line: `OK`
- `skills/coordinate/2026-12-08-test-main-freeze.sh` (reads the spec template): all OK, 0 wrong. Last line: `All checks passed.`
- `skills/coordinate/2026-12-13-test-lessons.sh` (lessons Finish): all OK, 0 wrong. Last line: `All checks are right.`
- `skills/discovery/2026-12-12-test-discovery-templates.sh` (reads `agents/qa-reviewer.md`): 113 passed, 0 wrong. Last line: `discovery templates: 113 passed, 0 failed`
- `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --no-tips --reporters silent .`: no new clones after the ignore markers (CI's first run found 3). Last line: `Duplications detection: Found 231 exact clones with 2678(3.08%) duplicated lines in 634 (12 formats) files.`
- `skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD`: clean. Last line: `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `skills/coordinate/2026-12-06-test-coordinate.sh`: partial, 595 OK, 0 wrong, including all 18 new switch tests, when it was stopped on the coordinator's decision. The 40 new and changed wording and decision checks, run by themselves: 40 OK, 0 wrong; after the early draft, the decision 122 block's 28 checks: 28 OK, 0 wrong. The full suite: not run here; CI runs it (`bash skills/coordinate/2026-12-06-test-coordinate.sh`).
- `hooks/2026-12-06-test-guard.sh`: partial, 1275 OK, 0 wrong, when it was stopped on the coordinator's decision. The full suite: not run here; CI runs it (`bash hooks/2026-12-06-test-guard.sh`).
- Skill evals for `coordinate`, `fix-dispatch` and `adopt-repo` (14 cases): not run, by the owner's standing instruction that Claude skill eval runs are off (one case was interrupted after starting). The command: `claude plugin eval . --case '<skill>-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish`.

## Decisions
- Decision 122 (decisions log): the building agent runs its own independent reviews before the pull request. It replaces only the reviews part of 115 and 119.
- `new-oq-1`: how a Codex worker gets read-only reviewers. Options: native subagents, the review adapter, or no reviews. Choice: the adapter, proven by one tiny review (BLOCKED with the right finding, checkout unchanged, about 73 s). Reason: native subagents inherit the worker's full access. Undo: point the Codex line in the worker rules back to request-only.
- `new-oq-2`: who picks the reviewers. Options: new path rules, or the size helper. Choice: the size helper plus the design reviewer's screen-file list. Reason: one set of path rules. Undo: edit that bullet in the worker rules.
- `new-oq-3`: the switch's shape, as the coordinator set it. Choice: `settings.worker_reviews` in State, `reviews <run id> [on|off]` and `init --reviews`, profile key `loop.workerReviews`, a `Worker reviews:` line in each spec. Reason: the existing settings path, no second store. Undo: remove the command and the spec line; workers then always review.
- `new-oq-4`: how often a finding goes back. Options: until fixed, or once per finding. Choice: once; a second time is decided under step c and logged. Reason: no endless loop, and reviews never gate a merge. Undo: edit "Once per finding" in rare cases d.1.
- `new-oq-5`: contested findings and `not run` reviewers. Options: send back, or accept with a log. Choice: accept, logged in the round log and the owner's summary. Reason: the task says a contest with a reason and an honest `not run` are allowed. Undo: edit "Accepted" in rare cases d.1.
- `new-oq-6`: the `--kit` and `--codex` flags for the size helper. Choice: `--codex` for Codex workers, `--kit` only when `origin/main`'s plugin manifest names zeroe-agentic. Reason: the security reviewer's note; keeps security for Codex changes. Undo: edit step 2 of the worker rules section.
- `new-oq-7`: the full coordinate and guard suites were not run locally after the change; the coordinator decided this (decision 32) and CI runs both.
- `new-oq-8`: what counts as a change with no reviews. Options: any wording change, or the size helper's `docs` size. Choice: `docs` size only (run without `--codex`), the same check the coordinator makes. Reason: the QA recheck found the two rules disagreed; wording in a rules or skill file can change behaviour. Undo: widen the skip bullet in the worker rules and rare cases d.1 together.
- `new-oq-9`: where the draft is held. Options: the skill's wording only, or also `home-merge`'s code. Choice: both; `home-merge` refuses unless `isDraft` is exactly `false`, so a missing field also holds. Reason: the owner asked for a test that the coordinator holds a draft, and only code can be tested. Undo: drop the `isDraft` line in `home-merge` and its test.
- `new-oq-10`: CI's copy scan counted three edited intended copies as new clones. Options: undo the edits, or mark the copies. Choice: `jscpd:ignore` markers with the reason, as the repo already does for the core rules. Undo: remove the markers.

## Open items
- `new-1` to `new-8` below.

## For the reconcile
**Scoreboard:** the node for building agents' own reviews (KIT-688) → **Current** at the reconcile. Line 9's "four optional reviewers" becomes "four reviewers, run by the building agent before its pull request and on request".
**Open items resolved:** KIT-688.
**New open items:**
- `new-1` — Say "Reviewers stay read-only and separate from the builder" in `skills/setup-mac/SKILL.md:52` · severity: low. It still says "optional reviewers". **Trigger:** next setup-mac change.
- `new-2` — Read `## Reviews` in the documentation skill's change record (`skills/documentation/SKILL.md:54`) · severity: low. It reads only the old review lines. **Trigger:** next documentation change.
- `new-3` — Name `loop.workerReviews` beside `loop.mode` in `skills/new-project/SKILL.md:48` · severity: low. **Trigger:** next new-project change.
- `new-4` — Add eval cases that the plain-word switch and review requests route to `/coordinate` (`evals/coordinate/`) · severity: medium. Only a grep checks the description now. **Trigger:** next coordinate eval change.
- `new-5` — Time more runs of the new flow, and one longer Codex review, before quoting a median · severity: low. **Trigger:** after five worker pull requests under decision 122.
- `new-6` — Let a skip pass when only the wording of a rules or skill file changes, if the size helper learns to tell wording from rules · severity: low. Codex workers with `--codex` never get size `docs`, so they always review. **Trigger:** a skipped review sent back for wording alone.
- `new-7` — Hold a draft in the terminal-mode merge path in code too (`merge-check.sh` or the terminal merge step), not only in the skill's words; GitHub itself refuses to merge a draft · severity: low. A merge-gate change needs its own task and the owner. **Trigger:** next merge-check task.
- `new-8` — Count an open draft as unfinished in `skills/watch-workers/SKILL.md:95` · severity: low. **Trigger:** next watch-workers change.
**Decided by the project manager:** `new-oq-1` to `new-oq-10`.
**Variances:** none.
**Bugs:** none.
