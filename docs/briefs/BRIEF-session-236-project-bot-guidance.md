# BRIEF — Session 236, project bot setup and guidance

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-236-kit672-project-bot-guidance` · **Item:** KIT-672

## Goal
Apply decision 121 to setup and active guidance within the KIT-672 dispatch.

## Decisions and assumptions
- new-oq-1. Where should setup check ownership? Reuse the installed /project-bot checks instead of adding a second inventory. They already cover conflicts and handover. Undo by reverting the setup references.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Isolated setup and adoption checks cover repeats, legacy edits, ownership and consent.
- Targeted tests, links, duplicate and share checks recorded. No live setup or paid runs.
