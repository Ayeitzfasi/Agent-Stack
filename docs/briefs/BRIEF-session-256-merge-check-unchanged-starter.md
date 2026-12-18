# BRIEF — Session 256: Clear the unchanged starter deploy job

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-256-kit706-merge-check-unchanged-starter` · **Item:** KIT-706

## Goal
Follow the KIT-706 dispatch so the coordinator can merge setup with the kit's unchanged deploy placeholder.

## Decisions and assumptions
- The dispatch sets the trust boundary. Record implementation choices at close.
- The loop tracks usage. Its workers skip the usage guard because it downloads a package.

## Done when
- The starter clears merge-check while edits and an attempted template substitution require a person.
- Shell syntax and share checks pass. CI runs the full coordinator tests.
