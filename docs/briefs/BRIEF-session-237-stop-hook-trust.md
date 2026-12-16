# BRIEF — Session 237, protect Codex Stop trust during kit updates

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-237-kit678-stop-hook-trust` · **Item:** KIT-678

## Goal
Investigate installer churn and protect users within the KIT-678 setup dispatch.

## Decisions and assumptions
- new-oq-1. What proves recovery? The manager chose to preserve approvals and require a completed turn with positive Stop evidence. Startup alone can miss execution failures and repeated approvals could conceal unexpected changes. Revisit this guidance if Codex supplies an equivalent execution check.
- Usage guard skipped in the loop because it downloads a package. The loop tracks usage.

## Done when
- Offline fixtures cover unchanged and changed installs, trust gaps and execution uncertainty.
- Setup, updater, duplicate and share checks recorded with remaining live verification.
