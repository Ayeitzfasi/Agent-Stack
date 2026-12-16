# BRIEF — Session 233: Run the loop from Home chat

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-233-kit671-home-chat-loop` · **Item:** KIT-671

## Goal
Let the project bot manage the agreed run directly as specified in the Home chat dispatch.

## Decisions and assumptions
- new-oq-1. How should Home share the terminal loop? Reuse the round and add a Home entry path, or build a second loop. Share the round to keep one set of safety checks. Revert the Home entry path to return to terminal-only operation.
- Usage guard skipped in the loop because it downloads a package.

## Done when
- Isolated fixtures cover takeover, dispatch, resumption, merge gates and cleanup, including refusals.
- Coordinate and skill options tests and the share scan pass. Report untested live behavior.
