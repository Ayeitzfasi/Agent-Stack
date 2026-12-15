# Incident

An incident is production broken or wrong for users: down, erroring, slow, or showing wrong data.

## Who

- **Acts:** the owner (the person who releases this project). Agents may read logs and propose a fix; they never deploy.
- **Tells the client:** the owner, and nobody else. Say what is wrong, what users see, and when the next update comes.

## Steps

1. **Confirm it.** Look at the uptime check, the error tracker and the site itself. Note the time it started.
2. **Roll back first** if the last release caused it or might have: `docs/runbooks/rollback.md`. Find the cause after users are safe.
3. **Tell the client** if they or their users are affected, then again when it is fixed.
4. **Write it up within a day**, in `docs/incidents/YYYY-MM-DD-<short-name>.md`: what happened, when it started and ended, who was affected, what was done, the cause, and what stops it happening again. No personal data in the write-up.
5. **Open a bug for the cause** with the bug template (`.github/ISSUE_TEMPLATE/bug.md`). It becomes a task whose first step is a failing test. The fix goes through a pull request into `main`, then a release, like any change.
