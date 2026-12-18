# SESSION-249 — Report skipped guard tests in review evidence — Close-out

**Date:** 2026-12-18 · **Brief:** [`BRIEF-session-249-review-evidence-skipped.md`](./BRIEF-session-249-review-evidence-skipped.md) · **Branch:** `session-249-kit699-review-evidence-skipped`
**Disposition:** **DONE**, not merged yet. CI runs the full tests.
**PR:** #35 — "Session 249: Report skipped guard tests in review evidence"
**Effort:** not measured because session usage totals are unavailable.

## What changed
- `skills/coordinate/2026-12-06-review-pr.sh` uses job links from the reviewed commit to label kit shards and their scripts run, skipped or unknown.
- `skills/coordinate/2026-12-06-test-coordinate.sh` covers successful jobs that skip tests, mixed results, missing logs, explicit skips and cached checks.
- `docs/briefs/` holds the session brief and close-out.

## Business rules
None

## Tests
- `bash -n skills/coordinate/2026-12-06-review-pr.sh` and `bash -n skills/coordinate/2026-12-06-test-coordinate.sh` each passed once with 0 wrong and no output.
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` passed once with 0 wrong, and once more with a private `--words` list made from local account and Git identity fields. Both ended with `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed once with 231 existing clones. Last line `time: 123.631ms`.
- `npx --yes --ignore-scripts jscpd@5.4.3 --baseline-from-ref origin/main --fail-on-new-clones 0 --fail-on-empty --no-tips --reporters silent .` passed once with no new copies. Last line `Duplications detection: Found 231 exact clones with 2678(3.05%) duplicated lines in 641 (12 formats) files.`
- Ran the evidence section of `2026-12-06-review-pr.sh` alone against GitHub checks on `a206fcb`. All five shard labels matched the logs. Both guard parts and the adapter were skipped. The coordinate, review-pr and rest shards ran. Last selected line `|     skipped: hooks/2026-12-15-test-codex-guard-adapter.sh`. The old reader listed guard-1 as running even with no log.
- `bash skills/coordinate/2026-12-06-test-coordinate.sh` and `bash hooks/2026-12-06-test-guard.sh` were not run locally by instruction. CI selects the guard tests. Skill evals were excluded.

## Decisions
- `new-oq-1` — How can reviewers tell what ran? GitHub check conclusions alone cannot distinguish conditional skips. Use the [job logs API](https://docs.github.com/en/rest/actions/workflow-jobs#download-job-logs-for-a-workflow-run) and exact script markers for the kit workflow. A mixed shard counts as run if any mapped script ran. The live read alone does not count as a guard script. Unavailable or ambiguous results stay unknown. To undo this choice, replace the log reader with explicit per-script results if the workflow starts publishing them.

## Open items
None beyond review and CI on the pull request.

## For the reconcile
**Scoreboard:** CI checks → **Current** at reconcile. Review evidence distinguishes skipped guard tests from executed scripts.
**Open items resolved:** KIT-699
**New open items:** none
**Decided by the project manager:** `new-oq-1`
**Variances:** none
**Bugs:** none
