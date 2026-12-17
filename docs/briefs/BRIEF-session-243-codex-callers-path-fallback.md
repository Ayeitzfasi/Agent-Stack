# BRIEF — Session 243: Check other Codex callers

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-243-kit667-codex-callers-path-fallback` · **Item:** KIT-667

## Goal
Apply the KIT-667 dispatch to coordinate tools without transferring sandbox or account trust.

## Decisions and assumptions
- Caller decisions follow the audit in the close-out.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Compare usage, handoff and review fixtures before and after. Check policy and share safety.
- Document each caller and verify CI on the open pull request.
