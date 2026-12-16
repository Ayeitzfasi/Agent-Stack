# BRIEF — Session 241: Verify a completed Codex turn offline

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-241-kit682-codex-turn-check` · **Item:** KIT-682

## Goal
Check sanitized evidence for one post-migration turn under the KIT-682 dispatch. Keep legacy verification independent.

## Decisions and assumptions
- Record evidence choices and reversals in the close-out. Use synthetic fixtures and confined offline discovery only.
- Usage guard skipped because it downloads a package. The loop tracks usage.

## Done when
- Synthetic complete and incomplete cases exercise the checker. Document the evidence boundary and owner path.
- Run the relevant offline regressions, share and copy scans. Report CI separately.
