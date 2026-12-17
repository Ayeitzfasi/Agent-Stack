# BRIEF — Session 245: Building agents run their own reviews

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-245-kit688-worker-run-reviews` · **Item:** KIT-688

## Goal
The agent that builds a change runs independent read-only reviews before it opens the pull request and fixes what they find, on Claude Code and Codex. The Task spec is the scope.

## Decisions and assumptions
- Decision 122 is the decisions-log row. It replaces only the reviews part of 115 and 119.
- `new-oq-1` — How does a Codex worker get read-only reviewers? Options: native subagents, the existing reviewer adapter or no reviews. Choice: the adapter on the local commit, if one tiny review proves it. Reason: OpenAI's subagent page says subagents inherit `--yolo` and that a custom agent file cannot replace it, so a native reviewer would have write access. Undo: point the Codex line in the worker rules back at request-only.
- `new-oq-2` — Who decides which reviewers run? Options: new path rules or the size helper. Choice: the size helper's answer plus the design reviewer's own screen-file list. Reason: one set of path rules. Undo: edit that bullet in the worker rules.
- The seven files outside the header were approved by the coordinator for the old review wording only.
- Usage guard: skipped in the loop (it downloads a package).

## Done when
- The worker rules hold the one full statement and every current rule points to it.
- The core rules, coordinate and share-scan checks pass, with counts before and after.
- The flow has run on this change, with its times in `docs/testing/`.
