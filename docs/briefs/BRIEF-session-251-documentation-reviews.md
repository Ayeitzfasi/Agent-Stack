# BRIEF — Session 251: Read the full review record

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-251-kit692-documentation-reviews` · **Item:** KIT-692

## Goal
Follow the KIT-692 task spec so change records include the reviews workers report under decision 122.

## Decisions and assumptions
- None.
- The loop tracks usage. The worker skips the Ledger usage guard because it downloads a package.

## Done when
- The record prefers `## Reviews`, retains the old fallback and treats PASS only as a review result.
- The heading check, share scan and duplicate check pass. The pull request records the reviews, timings and final checks.
