# BRIEF — Session 250: Count drafts as unfinished

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-250-kit698-watch-workers-draft` · **Item:** KIT-698

## Goal
Apply the KIT-698 task spec to the stopped-worker check in watch-workers under decision 122.

## Decisions and assumptions
- None beyond the task spec.
- The loop tracks usage. Its workers skip the Ledger usage guard because it downloads a package.

## Done when
- Step 7 checks draft status and requires a ready pull request and `worker_done` for completion.
- The draft wording check and share scan pass, with reviews and final GitHub checks recorded on the pull request.
