# BRIEF — Session 235: Prove Codex safeguards before changing the kit

**Date:** 2026-12-17 · **Mode:** autonomous · **Branch:** `session-235-kit674-codex-hook-safeguards` · **Item:** KIT-674

## Goal
Prove the three safeguards in the KIT-674 dispatch with hooks intact. Hold future packaging changes for coordinator verification on the same pull request.

## Decisions and assumptions
- Record choices and reversals in the close-out. Use temporary fixtures for recovery and setup.
- Usage guard skipped in the loop because it downloads a package.

## Done when
- Rule parity, fresh-process recovery, copy detection and the relevant existing suites pass. Verify the scan in the GitHub job on the exact head.
- After verification, prove discovery, fresh setup, upgrades and preserved Claude and Orca behavior. Leave live settings and installations alone.
