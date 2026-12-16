# BRIEF — Session 232: Teach one bot to learn and manage its project

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-232-kit670-project-bot` · **Item:** KIT-670

## Goal
Give the owner one project manager in Home, under the KIT-670 dispatch and [project bot plan](../../KIT_OPEN_ITEMS.md#one-bot-per-project).

## Decisions and assumptions
- Decision 121 is reserved. Record implementation choices in the close-out. Use synthetic evidence only.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- The skill and fixtures cover ownership, learning, approval, private memory and upkeep without touching a real bot.
- The project bot and skill options tests, share scan and duplicate check have recorded results. Leave the pull request open for CI and the coordinator.
