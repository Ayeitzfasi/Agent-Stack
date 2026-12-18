# SESSION-251 — Read the full review record — Close-out

**Date:** 2026-12-18 · **Brief:** [BRIEF-session-251-documentation-reviews.md](./BRIEF-session-251-documentation-reviews.md) · **Branch:** `session-251-kit692-documentation-reviews`
**Disposition:** DONE, not merged yet.
**PR:** #34 — “Session 251: Read pull request reviews in change records (KIT-692)”
**Effort:** Active time and token counts unmeasured because no session meter is available. UTC milestones belong in the pull request.

## What changed
- `skills/documentation/SKILL.md` gives the review source order and explains that PASS never authorizes a merge.
- `skills/documentation/2026-12-12-documentation.py` reads reviewer roles, results and fix rounds from bullets and tables in the description for Markdown and JSON.
- `skills/documentation/2026-12-12-test-documentation.sh` covers both formats, old records and stale verdicts.

## Business rules
None.

## Tests
- `bash skills/documentation/2026-12-12-test-documentation.sh` passed 72, 0 wrong after 69 passed on the draft. Last line `documentation: all checks passed`. Three checks failed on the old renderer (Markdown, JSON and stale PASS). Three more reproduced the reviewers’ findings on the draft. Both failing runs ended `documentation: 3 checks wrong`.
- `grep -n '## Reviews' skills/documentation/SKILL.md` matched once, 0 wrong. Its only line was
  ```text
  54:| Optional review | Read reviewer roles, verdicts and fix rounds from `## Reviews` in the pull request description. Only if that section is absent, use the newest `Coordinator review: PASS\|BLOCKED at <sha>` comment, then `Worker review:` lines as a fallback. A PASS records a review result and never authorizes a merge. |
  ```
- `python3 -I skills/coordinate/2026-12-12-share-scan.py scan --base origin/main --head HEAD` and a private repeat with `--words /dev/stdin` passed 2, 0 wrong. Both ended `share-scan: no secret and no personal detail in the lines origin/main...HEAD adds.`
- `npx jscpd@5.4.3 --no-tips --reporters ai .` completed twice, 0 errors. It found 231 existing copies (3.1%), none in the changed files. Last lines `time: 171.344ms` on the draft and `time: 176.962ms` after fixes.
- `claude plugin eval . --case 'documentation-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish` — not run by owner instruction. Both documentation cases were skipped.
- `bash hooks/2026-12-06-test-guard.sh` and `bash skills/coordinate/2026-12-06-test-coordinate.sh` — not run locally by instruction. CI selects its checks.

## Decisions
- `new-oq-1` — Should KIT-692 change the skill text alone or the renderer and tests too? The coordinator approved all three because the renderer builds the actual record. Revert the renderer and tests together to restore the previous output.
- `new-oq-2` — Should an empty or unrecognized section reuse old lines? Use `not recorded` to avoid attributing stale results to a new review. Only extract the four known roles, verdicts and rounds from existing pull request data. To use old lines for empty sections, change the fallback in `review_record` and its empty-section test.
- `new-oq-3` — Should a pipe in a bullet split columns? Keep the verdict before the pipe so finding text cannot replace it. Use table cells for rows, accept parenthesized commits and ignore fenced examples in the review lookup. Revert the parser changes and their three regression checks to restore the draft behaviour.

## Open items
No new work identified. The pull request tracks independent reviews and CI.

## For the reconcile
**Scoreboard:** Documentation change record → **Current** at reconciliation after merge. The renderer reads decision 122 reviews and keeps the legacy fallback.
**Open items resolved:** KIT-692
**New open items:** None
**Decided by the project manager:** `new-oq-1`, `new-oq-2`
**Variances:** None
**Bugs:** None
