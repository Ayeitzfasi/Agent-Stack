# Trying adopt-repo and new-project · 16 December 2026

Both pull requests passed after formatting the temporary Ledger files. **Creating a repository, pushing `main` and `prod`, and using a clean Mac were not tested.** Both existing sandboxes lacked `prod`. The workflows target pull requests into `main` or `prod`, so both trials used `main` as the base. Neither deployed.

`KIT` was this checkout at `1ad3477`. `CHECK` was `$KIT/skills/adopt-repo/2026-12-12-repo-setup-check.py`. The public GitHub records below link to each pull request through its `html_url` field.

## Adopt an existing project

| Step | Command | Result | Evidence |
|---|---|---|---|
| Prepare | `git switch -c trial/adopt-base` | worked | From `fe2476d` to `5229645`. Removed the agent pointer, hook, Orca file, checks workflow and worker rules. Ledger was already absent. |
| Read only | `python3 -I "$CHECK" check . --format both` | worked | Clean tree, identical index and config checksums. Six planned writes, one owner step, eight older lines, no production hold. |
| Apply | `git switch -c trial/adopt-result`, `cp -p`, append working rules, `/zeroe-ledger bootstrap` | worked | Four files restored. Ledger mirror off. No lines deleted. Playwright config retained Git blob `296507b` and AC-4 stayed intact. |
| Compare plan to diff | `git diff --numstat trial/adopt-base` | broke | Ledger appended 22 lines to a custom README the plan said would stay unchanged. |
| Repeat twice | `python3 -I "$CHECK" check . --remote` | worked | Both planned zero writes. Three present, two missing (branch and hook activation), two different (starter files and workflows). No hold. |
| Deferred | `git config core.hooksPath hooks` | not run | Correctly waits for remote `prod`. Template Orca file needs no fingerprint. No rule refresh, setting change or run setup. |
| CI | `git push origin trial/adopt-result`, `gh pr create`, `gh pr checks` | worked | [two-project-sandbox #5](https://api.github.com/repositories/1498336945/pulls/5) · `c2786bb` · Checks passed, Playwright 4/4, deploy skipped. |

<details>
<summary>Saved read-only plan before adoption</summary>

```text
| Step | What I found | What I'll do and why | What you need to do |
|---|---|---|---|
| Starter files | missing: 31 of 36 starter files present, 1 missing, 4 the repo's own | Copy the 1 missing files from the template. The 4 that differ stay as they are. | Nothing |
| main and prod | missing: main: local and on GitHub; prod: missing | prod is missing. prod is what goes live, so a person makes it (decision 23); I never push it. | Run `git push origin main:prod` in your own terminal |
| Pre-push guard | missing: hooks/pre-push missing; core.hooksPath not set | Copy hooks/pre-push from the template. Switch the guard on only once main and prod are on GitHub: it would refuse the initial prod push. | Nothing |
| Ledger | missing: no .ledger/ledger.json | Run `/zeroe-ledger bootstrap`: it creates the Ledger's own files, seeds each once from what the repo has, overwrites nothing, and sets the mirror off (decision 82). | Nothing |
| CLAUDE.md | differs: CLAUDE.md is there; lacks worker rules, Ledger section | Append the missing parts at the end of CLAUDE.md; nothing in it is changed or removed. The Ledger bootstrap adds its own section. | Nothing |
| orca.yaml | missing: missing | Copy orca.yaml from the template. | Nothing |
| Checks workflow | missing: 2026-12-06-checks-and-release.yml missing, 2026-12-13-e2e.yml differs | Copy the template's workflow through a pull request. Follow merge-check after green CI. | Nothing |
| Old review rules | README.md:41, .github/dependabot.yml:4, .github/pull_request_template.md:9, .github/pull_request_template.md:10, .github/pull_request_template.md:11, playwright.config.ts:10, .github/workflows/2026-12-13-e2e.yml:7, .github/workflows/2026-12-13-e2e.yml:14 | Offer one pull request for these lines only. Client repos stay read-only. | Review the proposed changes first |
| Does main deploy to production? | no: no workflow deploys on a push to main, and no host settings file | Agents may merge into main once the setup is done. | Nothing |

Pieces: 0 present, 6 missing, 1 differ. Planned writes: 6. Your steps: 1. Hold: no.
```

GitHub reported automatic branch deletion off. The existing run was left alone. Project board access required an unavailable scope. No sign-in or scope change was attempted.

</details>

## Start setup-trial

| Step | Command | Result | Evidence |
|---|---|---|---|
| Preflight | `gh auth status`, `gh api user --jq .login`, `gh repo view <owner>/setup-trial`, `ls "$KIT/templates/project"` | worked | Signed in already. Name lookup returned “Could not resolve”. Template present. |
| Copy and fill | `cp -R "${KIT}/templates/project/." setup-trial/`, `git -C setup-trial init -b main`, `git commit` | worked | Filled the Project section for the seeded Node sample. First commit `c29f54f` tracked 41 files including dotfiles. |
| Create | `gh repo create <owner>/<name> --private` | not run | Correct private default. Used the authorised existing remote instead. |
| Publish | `git push -u origin main` then `git push origin main:prod` | not run | Correct order and source. Both require the owner during setup. |
| Guard | `git ls-remote --heads origin`, `git config core.hooksPath hooks` | worked | Local trial exception before `prod`. Executable hook, local value `hooks`. No main or prod push attempted. |
| Ledger | `git switch -c setup-ledger`, `/zeroe-ledger bootstrap`, `python3 -I "$CHECK" check . --remote` | worked | Session 0, mirror off, zero writes, no hold. Five present, `prod` missing, README differs after indexing. |
| First install | `bash scripts/setup.sh` | broke | `npm ci` installed 199 packages and loaded one seed file. Only formatting failed, on `.ledger/ledger.json`. |
| Retry | `node_modules/.bin/prettier --write .ledger/ledger.json`, `bash scripts/setup.sh` | worked | JSON values unchanged. Node 22.15.0. `npm run -s typecheck`, `npm run -s lint`, formatting, audit threshold and licences passed. `npm test` exited 0 with **zero** Vitest tests. |
| CI | `git push origin trial/new-project`, `gh pr create`, `gh pr checks` | worked | Unrelated histories. Used the identical tree `89aaa25` on `a3121b9`. [zeroe-starter-ci-sandbox #10](https://api.github.com/repositories/1497654580/pulls/10) · `39f2934` · Checks passed, Playwright 3/3, deploy skipped. |
| Run, chat, trust and schedules | `round-state.py init --mode <mode>` and linked commands below | not run | Shorthand lacks required arguments. Full forms match CLI help. No Mac, Orca or Confluence changes. |

<details>
<summary>Exact commands reviewed but not run for the intended remote and project setup</summary>

The remote command looks correct for a newly created repository. The trial substituted the sandbox URL. The [loop guide](../2026-12-06-agentic-loop.md#set-up-the-project-run-and-chat) supplies the complete registration, chat, launch and schedule commands. Their flags match local help. The final three commands fit the optional separate worker account flow. Trust needs the owner. Confluence has no command here.

```sh
git -C <new folder> remote add origin https://github.com/<owner>/<name>.git
orca repo add --path "$DIR" --environment local --json
orca orchestration send --to bot:orchestrator --chat new --type handoff --subject "$REPO" --body "Set up the project chat for $REPO" --json
orca terminal create --environment local --worktree "path:$DIR" --title coordinator --json --command "orca orchestration run-create --environment local --objective '$REPO project coordinator' --json && codex --dangerously-bypass-approvals-and-sandbox 'Read run-current and wait for project setup from the orchestrator'"
orca orchestration send --to "run:$R" --type handoff --subject "$REPO setup" --body-file "$FILE" --json
python3 -I "$STATE" init "$R" --repo "$REPO" --repo-path "$DIR" --max-workers "$LIMIT" --branch-style "$STYLE" --github-user "$LOGIN" --mode "$MODE"
python3 -I "$STATE" project-chat "$R" --repo "$REPO" --repo-path "$DIR" --chat "$CHAT" --register
orca automations create --name "Coordinate $R" --trigger "*/20 * * * *" --bot orchestrator --runs-in "chat:$CHAT" --prompt "Check the saved route for $R and wake its coordinator for pending work. Never bind here."
orca automations create --name "Morning summary" --trigger "0 7 * * *" --bot orchestrator --runs-in chat --prompt "Check needs-you due and write the one morning summary."
python3 -I "$USAGE" read-screen --account "$ACCOUNT" --workspace "$DIR"
python3 -I "$USAGE" start-terminal --agent claude --account "$ACCOUNT" --workspace "$DIR" --title "Claude trust $ACCOUNT"
orca terminal read --terminal <handle> --screen --json
```

</details>

**Cross-checks.** `git grep` across all 54 adopted and 53 new tracked files found no old kit name, checkout path or remote. Other GitHub links were documentation and package funding links. Both duplicate checks found zero clones. Local HTTP checks returned 200 for health and 404 for an unknown item. Local gstack lacked Chromium, so the screenshots came from CI runs `49684818666` and `49684870627`.

## Problems in priority order

1. **Before release — disclose README changes.** `skills/adopt-repo/2026-12-12-repo-setup-check.py:332` promises to preserve differing files. `skills/zeroe-ledger/SKILL.md:277–279` requires an index. Show this append in the plan before approval.
2. **Before release — check Ledger formatting.** `skills/zeroe-ledger/adapters/README.md:53–61` uses compact JSON that the starter rejects. Include a formatting check before the commit at `skills/zeroe-ledger/SKILL.md:318`. The setup check planned zero writes before formatting.
3. **Before release — flag conflicting push rules.** The adopted CLAUDE.md lines 11 and 41 disagree on direct pushes to main. README lines 19 and 46 still describe a two-branch guard. The scan at `skills/adopt-repo/2026-12-12-repo-setup-check.py:287–297` flagged review text but missed this conflict. Report it without replacing local policy.
4. **Before release — correct the starter guide.** `templates/project/README.md:14,48` predicts that checks always fail. They run real checks and can pass without unit tests (`templates/project/package.json:17`). Explain the separate Playwright job.
5. **After release — review development dependencies.** `templates/project/package-lock.json:1530,1582,2689` produced three moderate audit findings through glob, minimatch and read-package-json. None crossed the high threshold.
6. **After release — clarify the expected result.** `skills/new-project/SKILL.md:105` expects every piece present. The Ledger index alone makes the README differ even after a successful setup.
7. **After release — expand the run command.** `skills/new-project/SKILL.md:46` and `skills/adopt-repo/SKILL.md:73` abbreviate initialisation. Point directly to the complete invocation at `docs/2026-12-06-agentic-loop.md:89` because the parser also requires the run, repo and checkout.

## Cleanup

Closed #5 and #10 without merging. Deleted only `trial/adopt-result`, `trial/adopt-base` and `trial/new-project`. Remote checks showed no trial branches and unchanged main tips. After attaching the CI screenshots to the kit pull request, removed the single temporary folder with both clones, setup-trial, dependencies, logs and downloaded evidence.
