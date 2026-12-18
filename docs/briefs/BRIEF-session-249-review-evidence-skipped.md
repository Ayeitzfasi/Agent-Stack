# BRIEF — Session 249: Report skipped guard tests accurately

**Date:** 2026-12-18 · **Mode:** autonomous · **Branch:** `session-249-kit699-review-evidence-skipped` · **Item:** KIT-699

## Goal
Give reviewers accurate evidence of which tests ran on the reviewed commit, as assigned in KIT-699.

## Decisions and assumptions
- No scope changes. Record the choice of evidence source in the close-out.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Evidence distinguishes run, skipped and unknown tests, including the adapter in the mixed shard.
- Shell syntax and share scans pass. GitHub runs the coordinate cases.
