# BRIEF — Session 242, validate Codex Git marketplace receipts

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-242-kit683-codex-cache-metadata` · **Item:** KIT-683

## Goal
Prevent false repair and rollback for a verified Codex Git package within the assigned KIT-683 scope.

## Decisions and assumptions
- new-oq-1 — How to establish receipt behaviour? Use a confined runtime and synthetic stores instead of reading an installation. This keeps private state out of the test and allows repeatable failures. Revisit the fixture if the runtime format changes.
- Usage guard skipped because it downloads a package and the loop tracks usage.

## Done when
- Preview, installation, upgrade and recovery tests distinguish generated metadata from damage.
- Both setup suites, confined package and turn tests, duplicate check, both privacy scans and pull request checks pass.
