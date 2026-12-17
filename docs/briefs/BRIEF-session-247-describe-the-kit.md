# BRIEF — Session 247: Describe the kit as it works today

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-247-kit690-describe-the-kit` · **Item:** KIT-690

## Goal
Rewrite the README's opening and the three plugin descriptions so a newcomer reads the one-bot-per-project flow (decision 121) and the optional pre-PR reviews of PR #27, matching the GitHub About box. Scope as in the Task spec.

## Decisions and assumptions
- new-oq-1: Should this branch wait for PR #27? Options: commit now and resolve conflicts later, or draft now and rebase after #27 merges. Choice: draft now, commit after #27 merges, as the spec orders. Reason: both touch the same files and #27's wording is newer. Undo: none needed.
- Usage guard: skipped in the loop (it downloads a package).

## Done when
- `jq empty` passes on both plugin.json files and marketplace.json.
- The share scan passes against origin/main.
- The README opening and descriptions match the About box and name the reviews as optional.
