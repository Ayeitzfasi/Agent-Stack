# BRIEF — Session 246: run the retired guard's tests only when the guard changes

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-246-kit689-guard-tests-on-change` · **Item:** KIT-689

## Goal
In `.github/workflows/2026-12-06-checks.yml`, run the two guard shards' guard test and the Codex guard adapter test only when a pull request or push changes a file that can change their result. Keep every other check, and keep the live read of the current pull request or pushed commit running every time. The Task spec (task_8e4bdee6ef95) is the scope.

## Decisions and assumptions
- new-oq-1. Question: when nothing relevant changed, should the guard shards end as skipped or as success? Options: skip the matrix legs at job level, or keep the jobs and skip only the guard scripts inside the step. Choice: keep the jobs; they end as **success**. Reason: the shard-map validation, the script count and the live read still run in every shard, and the `checks` job keeps its plain "every job succeeded" rule with no new case for skipped legs. Undo: revert this session's change to the workflow.
- new-oq-2. Question: which files count as guard inputs? Choice: the guard, the adapter, their two tests, what the guard sources or runs by its own source lines (`skills/coordinate/2026-12-06-workspace.sh`, `skills/coordinate/2026-12-11-profile.py`), and what the guard test itself reads or runs (`hooks/hooks.json`, `hooks/2026-12-06-core-rules.sh`, `hooks/2026-12-06-session-register.sh`, `hooks/pre-push`). The workflow file is left out, so this pull request can show the skip. Reason: those are every repo file the two tests read; a change to any other file cannot change their result. Undo: add or remove a path in the workflow's list.
- new-oq-3. Question: how does the live read of the current pull request or pushed commit keep running when the guard test is skipped? Choice: the shard that holds the guard test's last part runs the same read in the workflow step, with the same case name and the same GitHub token, only when it skips the guard test. Reason: the guard test cannot run that case alone, and its file is out of scope. Undo: revert the step.
- new-oq-4. Question: what if the change cannot be worked out? Choice: run the guard tests. This covers a push with no earlier commit, a missing commit, a pull request checkout that is not a merge, a failed `git diff` and any other event. Renames count both names (`--no-renames`). Undo: revert.
- Usage guard: skipped in the loop (it downloads a package).

## Done when
- `bash -n hooks/2026-12-06-test-guard.sh` passes and the share scan passes on this branch.
- This pull request's own run shows the guard shards and the rest shard skipping the guard scripts, the live read passing, and every job green.
- A throwaway branch that touches only the guard test runs both guard halves and the adapter test, and is closed and deleted unmerged.
