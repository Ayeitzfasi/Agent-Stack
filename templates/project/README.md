# Project starter template

| File | What it is for |
| --- | --- |
| `CLAUDE.md` | Working rules for an agent in this repo, with blanks for project name, purpose, stack, test command and PRD location. |
| `handoffs/.gitkeep` | Keeps the empty `handoffs/` folder in git. Handoff notes go here. |
| `docs/2026-12-06-prd-template.md` | PRD template. One section per `prd-ready-check` item. |
| `.github/pull_request_template.md` | Pull request description: what changed, why, how it was checked, what is left open. |
| `.github/workflows/2026-12-06-checks-and-release.yml` | Runs the checks on every pull request, and deploys from `prod` only. See "Branches, checks and release" below. |
| `.github/workflows/2026-12-13-e2e.yml` | Runs the Playwright end-to-end tests on every pull request into `main` and every push to `main`, and keeps the screenshots and report as an artifact. Deploys nothing, uses no secret. |
| `playwright.config.ts` | Playwright's settings: headless Chromium, the app started on localhost (port 3100) with the seed data, a screenshot of every test in `test-results/`. |
| `tests/e2e/` | One Playwright test per acceptance criterion. `AC-1.spec.ts` to `AC-3.spec.ts` are examples of three patterns; replace them with the project's own. |
| `scripts/2026-12-13-sample-app.mjs` | A stand-in app, run by `npm start`, that serves the seed data and `/health`. Replace it with the real app and keep the "start" script pointing at it. |
| `scripts/check.sh` | Installs dependencies with `npm ci`, then runs strict TypeScript checks, ESLint, Prettier, Vitest, migration checks when applicable, `npm audit --audit-level=high` and a licence check on production dependencies. |
| `hooks/pre-push` | Guard that stops a push to `prod` from this computer. A local backstop; see "What stops a direct push" below. |
| `.gitignore` | Keeps the Mac's folder files, `.env` and its variants (all but `.env.example`), installed dependencies and local files out of git. |
| `.env.example` | Every variable the app reads, each with a made-up value and a one-line comment. A `# required` comment makes `scripts/setup.sh` stop until the Mac's secrets file has that variable. |
| `orca.yaml` | Orca's per-repo settings: runs `scripts/setup.sh` in every new workspace, and a harmless log line before a workspace is removed. |
| `scripts/setup.sh` | Sets up a workspace: links `.env` to this Mac's secrets file, installs dependencies, loads the seed data and runs the checks once. Safe to run twice. |
| `scripts/seed/` | Made-up seed data and the script that loads it, so a worker's browser tests use test accounts and never a real one. |
| `docs/2026-12-12-secrets.md` | The secrets note: the name of each development secret and where its value lives. Never a value. |
| `README.md` | This file. |

To add a test for an acceptance criterion, copy the closest example in `tests/e2e/` to `tests/e2e/<criterion ID>.spec.ts` (for example `AC-4.spec.ts`), start the test's title with that ID, and commit it with the work. CI installs the browser and runs it. `npm run test:e2e` runs it locally only where Playwright's Chromium is already installed; a worker never installs it, and reads CI's result and screenshots instead.

After copying, make the first push and create `prod` (see "Create `prod` once" below), then run `git config core.hooksPath hooks` once so the pre-push guard is on.

## Branches, checks and release

Every project has two branches that last:

- `main` is where work is merged and checked. It is not live. A merge into `main` deploys nothing.
- `prod` is what goes live. Only `prod` deploys.

Work reaches them like this:

1. Open a pull request into `main` for CI. Orca workers stop at the open pull request. Without a coordinator run, a hands-on session follows core rule 8. In the loop, the coordinator runs `merge-check.sh` once at least one check succeeds on the current head and every other check succeeds or is skipped. The coordinator leaves owner decisions to a person and otherwise merges with `--merge --match-head-commit <full sha>`. The building agent runs its own reviews before the pull request, and more are available on request. No review authorizes a merge.
2. GitHub runs `scripts/check.sh` on every pull request into `main` or `prod`. These checks can pass before you add a unit test because Vitest runs with `--passWithNoTests`. Playwright end-to-end tests run in their own workflow on pull requests into `main` and pushes to `main`.
3. Workers, coordinators and hands-on sessions under core rule 8 may open or refresh one release pull request from `main` into `prod`. Only a person merges it. Agents never merge it, enable auto-merge, push to `prod` or deploy. After green checks, the loop lists the changes since the last release, test evidence and rollback steps there. Open the link in needs-you and follow [the checklist](docs/release-checklist.md).
4. That merge is a push to `prod`. GitHub runs the checks again, then the deploy job.

Direct pushes to `main` are allowed. The local pre-push hook refuses pushes to `prod`.

A GitHub Actions workflow is a file of steps that GitHub runs on its own computers when something happens in the repo, such as a new pull request. A runner is one of those computers.

### Fill in before the first release

- Add unit tests for the project's rules. If you change stacks, adapt `scripts/check.sh` and keep "How to run the tests" in `CLAUDE.md` in sync.
- The `deploy` job in `.github/workflows/2026-12-06-checks-and-release.yml`: replace the placeholder step with the host's deploy step. Until then a push to `prod` fails and nothing goes live.
- Secrets the deploy needs: see "Where the deploy secrets go" below.

### Where the deploy secrets go

A secret here is a password, key or token the deploy step needs to reach the host. Name each one in the workflow as `secrets.NAME`. Never put a value in a file in the repo.

When you replace the placeholder, pass each secret only to the step that needs it. For example, a deploy step that needs `DEPLOY_TOKEN` would include this block.

```yaml
env:
  DEPLOY_TOKEN: ${{ secrets.DEPLOY_TOKEN }}
```

Production deploy secrets live in one place only: the `production` environment, limited to the `prod` branch. They never go in repository secrets.

Why never repository secrets: GitHub hands repository secrets to every workflow run in the repo. That includes the checks on a pull request from any branch in the same repo, and that run uses the branch's own copy of the workflow. So any branch, an agent's included, could change the workflow and read the production credential, with no person involved. That would break the rule that only a person releases to `prod`. GitHub holds secrets back only from pull requests opened from a fork, and our agents work on branches in the repo itself.

What to do depends on the GitHub plan:

- GitHub Pro (a personal account) or GitHub Team (an organisation): these plans offer environments, environment secrets and "Deployment branches and tags" on private repos. In the repo on GitHub, open Settings, Environments, `production`. Under "Deployment branches and tags", choose "Selected branches and tags" and add only `prod`. Then add each secret under "Environment secrets", "Add secret". GitHub now gives the secrets only to a job that names the `production` environment and runs on `prod`. A pull request run is on `refs/pull/<number>/merge`, which does not match, so it gets nothing.
- GitHub Free with a private repo: the plan offers no environments and no environment secrets on private repos. So the project keeps no deploy secrets in GitHub at all. Leave the deploy job's placeholder step in place. Each push to `prod` then runs the checks and the deploy job fails, so nothing goes live from GitHub. The person who releases deploys by hand from their own computer, with the host's own tool, and keeps the credential there (for example in a password manager), never in the repo. The other way out is to move the repo to a plan with environments and follow the step above.

The limit to `prod` holds only while no agent can push to `prod`. That is the job of the pre-push guard and, where the plan has it, branch protection. See "What stops a direct push" below.

Sources, read on 6 Dec 2026:

- [Secure use reference](https://docs.github.com/en/actions/reference/security/secure-use): "Any user with write access to your repository has read access to all secrets configured in your repository."
- [Workflows](https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows): "Each workflow run will use the version of the workflow that is present in the associated commit SHA or Git ref of the event."
- [Events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows), `pull_request`: the run's `GITHUB_REF` is `refs/pull/PULL_REQUEST_NUMBER/merge`.
- [Using secrets in GitHub Actions](https://docs.github.com/en/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions): "With the exception of `GITHUB_TOKEN`, secrets are not passed to the runner when a workflow is triggered from a forked repository."
- [Managing environments for deployment](https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-deployments/managing-environments-for-deployment): "Users with GitHub Free plans can only configure environments for public repositories." and "Organizations with GitHub Team and users with GitHub Pro can configure environments for private repositories."
- [Deployments and environments](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments): environment secrets "are only available to workflow jobs that reference the environment"; on GitHub Free they "are only available in public repositories"; "Deployment branches and tags" are available on private repos "for users on GitHub Pro or GitHub Team plans", and the rule "is matched against the `GITHUB_REF` of the workflow run".

### Create `prod` once

A new project creates `prod` once, from `main`, right after the first push of `main`:

```sh
git push origin main
git push origin main:prod
git config core.hooksPath hooks
```

Creating `prod` is a person's step, typed in their own terminal. `/new-project` prints the command for them and never pushes `prod` itself. Enable the hook after creating `prod`.

### What stops a direct push

The pre-push guard in `hooks/pre-push` is a local backstop. Git runs it on one computer, before a push leaves it. It has two gaps:

- It runs only where `git config core.hooksPath hooks` has been set in that checkout. A fresh clone, another Mac or a cloud agent does not have it until someone sets it.
- `git push --no-verify` skips it completely.

The lock that holds for everyone lives on GitHub: a branch protection rule, or a ruleset. A ruleset is GitHub's newer form of the same thing: a named list of rules for the branches it names. Which one a project gets depends on its plan. GitHub's docs, read on 6 Dec 2026, and the rulesets page again on 7 Dec 2026:

- GitHub Free, private repo: protected branches are not in the plan, so neither works. Only public repos get them on Free.
- GitHub Pro, and an organisation on GitHub Team: branch protection rules work on private repos.
- Rulesets on private repos: GitHub's "About rulesets" page, read on 7 Dec 2026, says "Rulesets are available in public repositories with GitHub Free and GitHub Free for organizations, and in public and private repositories with GitHub Pro, GitHub Team, and GitHub Enterprise Cloud." So a GitHub Pro or Team project can use either a ruleset or a branch protection rule.

Where the plan allows it, turn this on for `prod`:

- Require a pull request before merging, so no one pushes straight to the branch. In a branch protection rule, under "Protect matching branches", tick "Require a pull request before merging". Under it, "Require approvals" sets how many approvals a merge needs: set it to what the team can give, because GitHub does not let someone approve their own pull request. Tick "Do not allow bypassing the above settings" too, so admins are held to it. A ruleset has a rule with the same name, "Require a pull request before merging".
- Stop force pushes and deletions. In a branch protection rule, leave "Allow force pushes" and "Allow deletions" unticked. In a ruleset, turn on "Block force pushes" and "Restrict deletions".
- In an organisation on GitHub Team, also restrict who can push to `prod` to the people who release.

Where the plan does not allow it, nothing on GitHub stops a direct push. What stands in for it is the person who merges into `prod`: they check, before each release, that `prod` holds only what came from `main` through a pull request. The pre-push guard still catches mistakes on any computer where it is switched on.

Sources: [GitHub's plans](https://docs.github.com/en/get-started/learning-about-github/githubs-plans), [About protected branches](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches), [Managing a branch protection rule](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/managing-a-branch-protection-rule), [About rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets), [Available rules for rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets), and [git push](https://git-scm.com/docs/git-push) for `--no-verify`.

### Approval before a deploy

The deploy job uses a GitHub environment named `production`. An environment is a named target, like a locked room for the deploy: it holds the deploy secrets, and on some plans it can make a person approve each deploy.

GitHub's docs, read on 6 Dec 2026, say what each plan allows for a private repo:

- GitHub Free: environments cannot be set up on a private repo. Environment secrets are only for public repos.
- GitHub Pro, and an organisation on GitHub Team: environments and their secrets work. A required approver does not; on these plans it is for public repos only.

So on these plans the release gate is the person who merges the pull request from `main` into `prod`. Sources: [Managing environments for deployment](https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-deployments/managing-environments-for-deployment) and [Deployments and environments](https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments).
