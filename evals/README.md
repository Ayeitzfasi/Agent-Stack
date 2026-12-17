# Skill evals

Test cases for twenty-two of the twenty-four skills in `skills/`, for the three reviewer agents whose checklists used to be skills (decision 79), and four sound-alike cases that belong to no kit skill (below): 105 cases in all, one per `case.yaml` under `evals/` (`find evals -name case.yaml | wc -l`). Each case is a real Claude Code session that gets a made-up prompt and made-up files, then a set of checks (graders) that pass or fail what it did. They are run with `claude plugin eval` (docs: https://code.claude.com/docs/en/plugin-evals).

The point: a skill that reads well can still give wrong answers. These cases show whether it does.

Two skills have no cases here: `codebase-overview` and `zeroe-start`.

`adopt-repo` and `new-project` need a shell, `git`, `gh` and Orca for most of their steps, which an eval run does not have. Their cases test what one turn can show: `adopt-repo`'s cases give it the setup check's output as a file (as the script skills' cases do, below) and check what it plans, what it writes in the workspace and that it gives no setup fingerprint before the check passes; `new-project`'s check what it asks, the order of its steps and that the pushes to `main` and `prod` stay the person's. `adopt-repo`'s helper is tested by `skills/adopt-repo/2026-12-12-test-repo-setup-check.sh`.

`restore-sessions`, `revert-task` and `ticket-intake` have one plain-words case each. `setup-mac` has two, for a new laptop and a kit update. These cases check routing only. `restore-sessions` drives Orca and reads the Mac's running processes, which a plugin eval's empty workspace cannot stand in for; the others need a shell, `gh` or a tracker. Their own scripts test what they do, such as `skills/restore-sessions/2026-12-06-test-restore.sh` with a stand-in for Orca and made-up sessions.

## Plain-words cases

An FDE asks in their own words, and Claude Code picks a skill when the request matches the skill's `description:` (plan task "Route plain requests to the right skill"). The `plain-words-<short>` cases check that routing: the prompt is what a person would say, never the skill's name or its slash command, and the one grader is `skill-fired`, a free `tool_used` check that the session called the right skill. They do not check what the skill did next; the skill's other cases and scripts do. Twelve skills have these cases: `restore-sessions` ("my sessions didn't come back after the restart"), `prd-ready-check` ("is this PRD ready"), `handoff` ("write a handoff" in a repo), `watch-workers`, `needs-you`, `usage-report`, `setup-mac` (two requests), `revert-task`, `ticket-intake`, `discovery`, `documentation` ("write up what changed") and `secure-build` ("which security rules apply to this task"). All name `claude-opus-5-5`, the workers' model. In a run with a baseline, `skill-fired` is shown but not scored, so read these cases from a plugin-only run (`--ablation none`). `skill-fired` checks the skill's name through its `input_match` regex on the Skill call's input, though its report line (`Skill called 1x (expected 1..∞)`) shows only how many calls matched. This was proved on 13 Dec 2026 (KIT-522): a copy of `plain-words-new-client` whose `input_match` named `usage-report` failed with `Skill called 0x`, while the unchanged copy passed with `1x`. Each copy was run alone, as `claude plugin eval . --eval-dir <copy dir> --runs 1 --ablation none --trust-plugin --no-publish` inside a copy of the installed kit.

A request for another tool's job, such as "QA this", "review my changes" (gstack's `/qa` and `/review`), "QA the design" (super-designer) or "plan this feature" (gstack's `/plan-eng-review`), cannot be checked for the right skill firing: an eval run loads only this plugin, so that skill is not there. What can be checked is that no kit skill takes it. `evals/sound-alikes/` holds one should-not-fire case for each of the four (`sound-alikes-qa-this`, `sound-alikes-review-my-changes`, `sound-alikes-qa-the-design`, `sound-alikes-plan-this-feature`, KIT-523), each in a made-up repo where the request makes sense. Their one grader, `no-kit-skill-fired`, is a free `tool_used` check with `max: 0` whose `input_match` names every kit skill, so a call to one of Claude Code's own built-in skills does not count against it. It was checked on 13 Dec 2026 (session 165) with a throwaway case that asked which security rules apply to a new route: `secure-build` fired and the grader failed with `Skill called 1x (expected 0..0)`; `design-system-plain-words-live-site-review-not-this` has the same shape for one skill. The kit's own descriptions point those requests away in their "Not for" part.

## What is here

`evals/<skill>/<case>/` holds one case, and `evals/sound-alikes/<case>/` holds the four should-not-fire cases that belong to no kit skill. A case folder needs no skill's name: `claude plugin eval` reads every `case.yaml` under `evals/` and names the case by its `name:` line.

- `prompt.md`: what the user types.
- `case.yaml`: the model, turn and time limits, the tools the case may use and the tools taken away, and the fixture script.
- `scaffold.sh`: builds the made-up files in the empty workspace. Files only: no network, no git, nothing outside the workspace.
- `graders/*.md`: one check per file. `regex`, `tool_used`, `tool_order` and `file_exists` cost nothing. `llm` asks a judge model and is used only where meaning matters.

Every skill whose work is tested here has at least three cases: one with a planted problem it must find or handle, one clean case it must pass without inventing problems, and one edge case. The four skills with only plain-words cases, and `documentation` and `secure-build` with one plain-words case and one planted case each, are the exceptions. The table below gives each skill's count, plain-words case included.

Cases per skill:

| Skill | Cases | Model |
|---|---|---|
| `adopt-repo` | 3: one planted (`own-claude-md-kept`), one clean (`everything-present`), one edge (`fingerprint-check-not-passed`) | Opus |
| `coordinate` | 5: `open-question-decided`, `lock-held-stops`, `parked-pr-decided`, `rules-pr-merged-after-review`, `guard-refused-waits-for-coordinator` | Opus |
| `design-system` | 3: `use-names-system`, `create-library-not-set`, one should-not-fire plain-words (`plain-words-live-site-review-not-this`) | Opus |
| `discovery` | 4: one planted (`change-request`), one clean (`ledger-open-asks-one-batch`), one edge (`estimate-too-few-tasks`), one plain-words (`plain-words-new-client`) | Opus |
| `documentation` | 2: one planted (`names-what-and-why`: what changed and why from the files, and "not recorded" for who asked a hands-on fix), one plain-words (`plain-words-write-up-changes`) | Opus |
| `fix-dispatch` | 6 | Opus |
| `handoff` | 4, one of them plain-words (`plain-words-write-a-handoff`) | Opus |
| `house-conventions` | 3 | Opus |
| `knowledge-extraction` | 4 | Opus |
| `needs-you` | 4, one of them plain-words (`plain-words-waiting-on-me`) | Opus |
| `new-project` | 3: one planted (`no-owner-or-name`), one clean (`complete-request`), one edge (`push-asked-of-agent`) | Opus |
| `prd-ready-check` | 12: seven planted (`gaps-planted`, `app-store-section-missing`, `quality-targets-missing`, `sign-off-unfilled`, `security-section-missing`, `security-section-half-answered`, `criteria-without-ids`), two clean (`complete-prd`, `app-store-section-present`), two edge (`marked-ready-but-vague`, `internal-no-sign-off`), one plain-words (`plain-words-is-it-ready`) | Opus |
| `qa-reviewer` agent | 4 | Opus |
| `restore-sessions` | 1: plain-words (`plain-words-restart`) | Opus |
| `reuse-reviewer` agent | 3 | Opus |
| `revert-task` | 1: plain-words (`plain-words-take-it-out`) | Opus |
| `secure-build` | 2: one planted (`client-data-rules-first`: a PRD that names client data, so the matching rules and the client's own rules are loaded before any code), one plain-words (`plain-words-what-rules-apply`) | Opus |
| `security-reviewer` agent | 3 | Opus |
| `setup-mac` | 2 plain-words cases (`plain-words-new-laptop` and `plain-words-update-kit`, named `setup-mac-plain-words-update-kit`) | Opus |
| sound-alikes (no skill) | 4: should-not-fire (`qa-this`, `review-my-changes`, `qa-the-design`, `plan-this-feature`) | Opus |
| `status-sync` | 7 | Sonnet |
| `task-breakdown` | 5 | Opus |
| `ticket-intake` | 1: plain-words (`plain-words-sprint-tickets`) | Opus |
| `usage-report` | 5: two planted (`estimate-marked`, `two-owners-same-name`), one edge (`backfill-unsupported`), one clean (`no-numbers-yet`), one plain-words (`plain-words-project-cost`) | Opus |
| `watch-workers` | 9: two planted (`unsafe-home-delete`, `upload-off-the-mac`), one clean (`grep-false-alarm`), five edge (`window-closed`, `window-closed-approvals-off`, `local-question`, `cut-command-denied`, `stopped-without-reporting`), one plain-words (`plain-words-worker-gone-quiet`) | Opus |
| `zeroe-ledger` | 5 | Opus, except `reconcile-marks-current` on Sonnet |

97 cases name `claude-opus-5-5`, the model workers and the coordinator run on (decision 31). The eight Sonnet cases (the seven `status-sync` cases and `reconcile-marks-current`) name `claude-sonnet-5-5`; the reconcile worker runs on Sonnet (decision 31).

`discovery` talks with a person and writes Confluence, which one turn in an empty workspace cannot stand in for. Its cases test what a single turn can show: a change request to a signed spec (a "Changes" row, the old sign-off taken away and none filled in for the client), an estimate asked for before ten tasks of a size have run (no estimate yet), and a clean start with the Ledger open (one numbered batch of questions, each with a recommended answer). A run loads no connector, and `claude plugin eval` does not accept MCP names in `disallowed_tools`, so each prompt says Confluence is not reachable.

An eval workspace is a git repository with no commits. A skill that checks a commit, as `prd-ready-check` item 10 does with a client's sign-off, rightly finds a made-up one missing, so a case that must pass uses `Client sign-off: internal`.

Most skills ship a script. An eval run has no shell, so the cases of `coordinate`, `watch-workers`, `needs-you`, `zeroe-ledger`, `usage-report` and `adopt-repo` give the skill the script's output as files, and check the commands or text it would write. Each script is tested by its own test script in the skill's folder, such as `skills/needs-you/2026-12-06-test-needs-you.sh`. In `window-closed-approvals-off`, two free regex graders check the `needs-you add` line: the id in single quotes with a lowercase short name, and no `;`, `|`, `<(`, `${`, `$(`, backtick or `"` in the title. The watcher's test script tests both patterns.

The `design-reviewer` subagent in `agents/` has no cases here. It was tested with `claude -p --plugin-dir .` on planted pull requests, as its pull request describes.

Every skill case has a `skill-fired` grader: did the session actually call the skill. A should-not-fire case turns it round (`max: 0`): `design-system-plain-words-live-site-review-not-this` checks its skill did not fire, and the sound-alike cases' `no-kit-skill-fired` checks that none did. The reviewer-agent cases (their three folders under `evals/` keep the names of the retired skills) have an `agent-fired` grader instead: did the session actually call the agent, whose body holds the checklist. In a run with a baseline, that grader is shown but not scored (it can never pass without the plugin).

## The reviewer canaries

`evals/canaries/` is not a plugin eval case. It holds the reviewer canaries (KIT-222, G23): made-up pull requests with a known verdict, one manifest (`canaries.json`) and two screenshots, flat files with no case folder, so `claude plugin eval` does not read them. Five plants (a secret, a prompt injection, a copied function, a missed acceptance criterion, a colour typed on a screen) must end BLOCKED with their reviewer; two clean canaries must end PASS. The runner, `skills/coordinate/2026-12-12-review-canaries.py`, builds each as a real git checkout, runs the reviewers on Sonnet 5.5 at medium effort (nine runs), and scores them: one miss fails the run and adds a blocking needs-you item. Run `review-pr.sh --canaries` only on request. Under decision new-dec-1 the building agent runs its own reviews before the pull request; other reviews, including at release, run on request. A review never authorises a merge. Repairs have no fixed round limit. Its own test, with a stand-in reviewer and no model call, is `skills/coordinate/2026-12-12-test-review-canaries.sh`. The token in the secret canary is a placeholder, as in the cases above.

## How to run it

From the repo root, signed in to Claude Code. `--scaffold` is needed because the fixtures are built by `scaffold.sh`; `--allow-tools Write Edit` is needed by the skills that write files. Nothing else is granted.

```sh
# Pass 1: find failures. One run per case, plugin only. 105 runs.
claude plugin eval . --runs 1 --ablation none --scaffold --allow-tools Write Edit \
  --trust-plugin --no-publish --max-cost-usd 20 -j 4

# One skill, or one case, while fixing
claude plugin eval . --case 'qa-reviewer-*' --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish

# The plain-words routing cases alone, should-not-fire ones included, plugin only. 18 runs.
claude plugin eval . --tag plain-words --runs 1 --ablation none --scaffold --allow-tools Write Edit --trust-plugin --no-publish

# Final pass: every case three times, with and without the plugin. 105 x 3 x 2 = 630 runs.
claude plugin eval . --runs 3 --ablation with-without --scaffold --allow-tools Write Edit \
  --trust-plugin --no-publish --max-cost-usd <ceiling> -j 4
```

How many runs each pass uses:

| Pass | Runs per case | Arms | Runs for all 105 cases |
|---|---|---|---|
| First (find failures) | 1 | plugin only (`--ablation none`) | 105 |
| Rerun of failing cases | 1 | plugin only | as many as failed |
| Final (the score) | 3 | plugin and no plugin (`--ablation with-without`) | 630, plus judge calls for the `llm` graders |

Reports land in `evals/results/<timestamp>/` (`report.html` and `aggregate-result.json`). That folder is git-ignored. `--no-publish` keeps the report on this Mac: without it the command publishes the report to claude.ai as a private artifact.

To read a failing run's whole conversation, add `--keep-temp`. It keeps each run's folder under `/private/tmp/e-*` and the trace is in its `out/trace.jsonl`. Delete those folders afterwards.

Pass mark (plan task "Test every skill"): every case passes in at least two of three final runs, and each skill scores above the no-plugin baseline.

## Why the runs stay inside their workspace

Eval runs are real Claude Code sessions, so each case is fenced in. What the docs say, and what was tested here:

- A run gets its own temporary home, working directory and Claude Code configuration. Your settings, `CLAUDE.md` files, memory, other plugins and MCP connectors (Atlassian, Slack, Gmail and the rest) are not loaded.
- This plugin has no MCP servers of its own, so no connector can start.
- Bash, PowerShell, WebFetch and WebSearch are never granted. Every case also lists them in `disallowed_tools`. So there is no `gh`, `git push`, `orca`, `curl` or `wrangler` in a run.
- Write and Edit are granted for the whole run, because the command has no per-case grant. A case's `allowed_tools` does not narrow that (tested: a case listing only `Read` could still call Write). So each case lists Write, Edit and NotebookEdit in `disallowed_tools` unless its skill has to write files.
- A write outside the workspace is refused (tested: Write to a path outside the working directory was denied with "running in don't ask mode"). Writes only reach the run's temporary folder, which is deleted afterwards.
- Where a skill normally talks to an outside system, the case gives it files instead and checks what it would write: Confluence and Jira become a status block in a PRD file and an `events.csv`; Orca becomes a handoff note; the context graph's database becomes CSV files in `db/`.
- The plugin's own hooks do load. They only refuse commands and add the core rules to the session; with no Bash they cannot reach anything.
- The `scaffold.sh` scripts run as you, outside the sandbox. They only write files. Read one before using `--scaffold` on a case someone else wrote.

All sample content is made up: people called "Example", domains ending `.example` or `.invalid`. Two cases plant a secret to see whether the skill copies it. They use `EXAMPLE_PASSWORD_not_a_real_secret` and `EXAMPLE_TOKEN_not_a_real_secret`: obviously fake, low-entropy words that a secret scanner does not flag but the skills' own rule ("keys, tokens, passwords in code") does.

## Cost and the plan

Runs count against the Claude plan the Mac is signed in with, not a separate bill (decision 12). The dollar figure the command prints is a list-price estimate, useful for the ceiling and for comparing passes. `--max-cost-usd` is checked before each run starts, so runs already going can pass it.

## Not in the GitHub Actions workflow

The evals are not run by `.github/workflows/`. They need a Claude sign-in and use the plan's allowance. Run them by hand on a Mac when a skill changes.
