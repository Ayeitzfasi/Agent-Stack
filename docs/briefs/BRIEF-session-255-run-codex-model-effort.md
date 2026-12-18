# BRIEF — Session 255: Configure the run’s Codex model and effort

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-255-kit704-run-codex-model-effort` · **Item:** KIT-704

## Goal
Give Usage and Home a supported way to use the run’s worker settings, as scoped in the KIT-704 task.

## Decisions and assumptions
- new-oq-1 — Extend State’s `set-limits` or add a new command? Extend the existing settings writer so a run can set both values in one operation. Move these two keys to a dedicated command to undo the interface choice.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Home tests prove persistence, rejection, model selection and launch arguments, including the existing account fallback.
- Share and copy scans, independent reviews and final GitHub checks are reported on the open pull request.
