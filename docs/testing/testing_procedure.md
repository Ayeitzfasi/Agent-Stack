# Agent-Stack — Testing Procedure

> How to run the kit's tests and what pass and fail mean. The checks workflow,
> `.github/workflows/2026-12-06-checks.yml`, is the source: this page points at it and
> does not replace it. Refresh it when the test setup changes.

**Last updated:** 15 Dec 2026.

## How to run

The kit shell tests are named `*-test-*.sh`. Include `bash skills/2026-12-12-test-skill-options.sh` in a full local pass. The workflow's step "Run every kit
test script" says which folders it searches, how many scripts it expects, and the
settings some tests need (the guard test's live checks, for example). Read that step
rather than a copy here, so the two cannot drift.

To run one test, from the repo root: `bash <script>`, for example
`bash templates/2026-12-06-test-template-release.sh`.

## Harnesses

| Harness | Scope | How to run |
|---|---|---|
| Kit test scripts | the hooks, the skills' helper scripts and the starter template | `bash <script>` for one; all of them through the checks workflow |
| Checks workflow | every check the kit has on a pull request; its jobs are listed in the workflow file | runs on GitHub; read the run on the pull request |
| Optional Orca footer | status and usage in a mock host | `orca plugin test plugins/2026-12-07-usage-footer` |
| Skill evals | the skills' behaviour, case by case (`evals/`) | `claude plugin eval`; see `evals/README.md` |

## Pass / fail criteria

- Green means every test script exits 0 and the checks workflow passes on the pull
  request's head commit. A failed script prints `TEST FAILED: <path>` in the workflow's
  log.
- [setup-mac update](../../skills/setup-mac/SKILL.md#update-the-kit) refreshes the installed tools and bots. A passing test alone does not establish live operation.

## Adding a test

Name it `YYYY-MM-DD-test-<what>.sh` beside what it tests, in `hooks/`, a skill's folder or
`templates/`, so the workflow finds it by pattern. A change is done when its own test and
every other test pass.
