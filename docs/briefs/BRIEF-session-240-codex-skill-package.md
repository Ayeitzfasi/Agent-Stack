# BRIEF — Session 240 — Verify the Codex skills package

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-240-kit681-codex-skill-package` · **Item:** KIT-681

## Goal
Integrate the reviewed inline manifest and protect setup and refresh under the KIT-681 dispatch. Keep all evidence offline and leave activation to the owner.

## Decisions and assumptions
- Record implementation choices and reversals at close.
- Usage guard skipped in the loop because it downloads a package. Loop tracking applies.

## Done when
- Confined discovery distinguishes the committed package from the legacy and injected controls. Independent safeguards still pass.
- Synthetic setup and upgrade tests cover verified refresh and recovery. Check affected guidance, duplication and sharing before opening the pull request.
