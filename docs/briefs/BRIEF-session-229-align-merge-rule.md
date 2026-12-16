# BRIEF — Session 229: Align merge guidance with core rule 8

**Date:** 2026-12-16 · **Mode:** autonomous · **Branch:** `session-229-kit658-align-merge-rule` · **Item:** KIT-658

## Goal
Resolve the KIT-658 wording conflicts identified in session 225 without changing the loop or release controls.

## Decisions and assumptions
- `new-oq-1` — Does the kit's own CLAUDE.md need a cross-project exception? Its merge rules govern this repo and its bound coordinator. Leave them alone to avoid suggesting this run is optional. Revisit if the file becomes shared project guidance.
- The loop tracks usage. Workers skip the usage guard because its check downloads a package.

## Done when
- The named passages distinguish a coordinator run from hands-on work and keep human-only actions intact.
- Temporary new and adopted projects carry the right rules and the helper recognises them.
- Record baseline and final checks, sharing and duplicate results.
