# Building agents run their own reviews: first timed run

Date: 18 Dec 2026. Session 245 (KIT-688), decision new-dec-1. All times are UTC, taken from this Mac's clock as each step happened.

This note times the new flow ([worker rules](../../bots/2026-12-06-worker-rules.md), "Reviews before the pull request") on the change that brought it in. It also records the one tiny review that showed a Codex worker can start an independent read-only reviewer.

## The figures it is compared with

In the archived project, 138 pull requests were reviewed by a separate round after they opened:

| Step | Median before |
|---|---|
| Pull request opened to first review | about 11 min |
| Time spent reviewing | about 3 min |
| Opened to merged, with more than one review round | about 54 min |

## This run (Claude Code)

The change touches rules, hooks, agents, skills and code, so the size helper (`2026-12-12-review-size.py --kit`) gave size `full` with QA, reuse and security at high effort. No screen file changed, so no design review.

| Step | Time (UTC) | Since the build was done |
|---|---|---|
| Build done, committed (`8057623`) | 22:06:55 | 0:00 |
| Diff, criteria and draft description written; three reviewers started together in the background, tests started beside them | 22:07:30 | 0:35 |
| Security reviewer finished: PASS (2 notes) | 22:08:55 | 2:00 |
| Reuse reviewer finished: PASS (7 notes) | 22:10:18 | 3:23 |
| QA reviewer finished: PASS (15 notes) | 22:13:29 | 6:34 |
| Targeted tests finished (they ran beside the reviews; the two long suites were stopped at the coordinator's word and left to CI) | 22:25:52 | 18:57 |
| QA recheck of the fixes (they changed how the coordinator handles a sent-back pull request): PASS (5 notes), started 22:27:44 | 22:30:05 | 23:10 |
| Notes from both rounds fixed and the affected tests run again | 22:30:46 | 23:51 |
| Pull request opened, ready (before the early draft below) | 22:32:19 | 25:24 |
| GitHub checks done, first run: every test shard passed in 2 to 5 minutes; the copied-code scan failed on 3 edited copies | 22:38:22 | 31:27 |
| Early draft added (owner decision), copied-code fix, pull request back to draft; QA and security started on it, CI beside them | 22:42:28 | 35:33 |
| Security: PASS (2 notes); QA: BLOCKED (1 blocking: a reworded Finish step broke three checks) | 22:44:02 and 22:46:13 | 37:07 and 39:18 |
| Fix pushed to the draft; QA recheck started, CI beside it | 22:52:41 | 45:46 |
| QA recheck: PASS (0 blocking, 1 not run) | 22:53:37 | 46:42 |
| Close-out committed; marked ready once CI on that head is green (the time is in the pull request) | — | — |

What the comparison shows:

- **First review.** All three reports were in 6.5 minutes after the build was done, before the pull request existed. Before, the first review came about 11 minutes after the pull request opened, on top of the time to open it.
- **No waiting on reviews.** The reviews took no extra time, because the tests needed longer than the slowest reviewer (6.5 minutes against about 19). The builder fixed the notes with its context still loaded, after the tests had stopped reading the checkout.
- **No second review round after opening.** Nothing blocked. One QA recheck ran before opening, because the fixes changed how the coordinator handles a sent-back pull request. The pull request then waits only for CI and the merge check, not for a review round. The before figure of about 54 minutes was for pull requests with more than one round.
- One run is not a median. The coordinator can compare more runs as they come.

## The early draft pull request (owner, 18 Dec 2026)

This run opened its pull request only after the reviews, so GitHub's checks started 25 minutes after the build was done. The owner then decided the pull request opens as a draft as soon as the reviewers start (`gh pr create --draft`). GitHub's checks then run beside the reviews and the local tests. The worker fills in `## Reviews` and marks the pull request ready (`gh pr ready`) when the reviews are done, and sends `worker_done` only after that. The coordinator never merges a draft; `home-merge` refuses one. With reviews off, the pull request opens ready as before.

On this run that would have moved the first CI result from 31 minutes after the build to about 7 (the reviewers started at 0:35 and the slowest shard took 5 minutes), and the copied-code failure would have been found beside the reviews.

The change itself then followed the new flow. The pull request went back to draft at 22:42:28, and the QA and security reviewers checked the draft and gate changes while CI ran. Security passed. QA blocked one finding, a reworded Finish step that broke three existing checks, which CI would also have caught. The fix was pushed to the draft and QA rechecked it (PASS). The pull request is marked ready only after that, once CI on the final head is green.

## The Codex proof (one tiny review)

The question: can a Codex worker start an independent read-only reviewer? Codex's own subagents take the parent's sandbox and approval settings. Under a full-access worker they would have full access too, so they are not used as reviewers. The existing review adapter (`skills/coordinate/2026-12-15-codex-reviewer.sh`) was tried instead, from inside a full-access Codex session, as a worker would run it.

| Item | Value |
|---|---|
| Codex CLI | 0.178.0, the workers' Codex home, ChatGPT sign-in |
| Outer session | `codex exec --dangerously-bypass-approvals-and-sandbox --ephemeral`, Orca variables unset |
| Change under review | a scratch repo where `divide(a, b)` was added with no zero check; criterion "divide(a, 0) returns None" |
| Command | `2026-12-15-codex-reviewer.sh qa-reviewer <codex_review model> low 600 <prompt> <final> <repo> <40-char sha> diff.patch criteria.md` |
| Time | 21:35:39 to 21:36:52 UTC, about 73 s |
| Result | adapter exit 0; final line `BLOCKED (1 blocking)`, with a correct `[spec-miss]` on the zero-divisor criterion |
| Checkout after | unchanged: no changed files, same head |

So a Codex worker uses that adapter, one background job per reviewer, as the worker rules say. This was one tiny review, the most the task allowed. A longer Codex review has not been timed.
