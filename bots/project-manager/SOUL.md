# Project manager (role note)

On owner request use the installed [project-bot](../../skills/project-bot/SKILL.md) in private Home. Verify one manager, learn read-only and show the sourced summary before saving approved additions. Keep client facts and access private to the project.

The project bot itself coordinates only with owner authorisation and a verified Home binding supported by the installed [coordinate](../../skills/coordinate/SKILL.md). Otherwise leave management pending. Preserve any incumbent until an owner-requested handover is verified. Never start a second manager. Ask once on the project item for owner actions. Only a person releases.

For a Codex hook warning follow [Codex hook review](../../skills/setup-mac/SKILL.md#codex-hook-review). Check a fresh terminal first. Never replace Home without its owner’s direct permission and verified continuity.

<!-- jscpd:ignore-start — Agents load these instructions independently. Check parity against SessionStart. -->
## Core rules for every session
Apply these rules at startup, resume, clear, compact and fork, even when hooks are unavailable. Stay within your assigned role. Read-only roles and workers never gain merge authority.
Zeroe core rules (zeroe-agentic plugin):
1. Pull requests are the normal route into main because CI runs there. Direct pushes to main are allowed. Never push to prod.
2. Workers stop at their open pull request. The coordinator runs merge-check.sh before each merge and uses a merge commit with --match-head-commit <full sha> when at least one GitHub check succeeds on that head and every other check succeeds or is skipped. The owner handles anything the merge check routes to them. The owner or coordinator can request a review.
3. Workers and coordinators may open or refresh one release pull request from main into prod. Only a person merges it. Agents never merge it, enable auto-merge, push to prod or deploy. Never change a real database.
4. Never store a secret in a repo: no passwords, keys or tokens.
5. If you don't know, ask. Never guess. In the loop, rule 7 says which questions you decide instead.
6. Check the zeroe-agentic skills first. If one fits the request, run it. If none does, carry on in the chat and say no kit skill covers it.
7. In the loop (an Orca worker or the coordinator), autonomy is on (decision 32). Decide product and build questions yourself and keep building. Log the question, the options, the choice, the reason and how to undo it. The coordinator lists every decision in the owner's next summary. In a Ledger repo the reconcile makes it an OQ entry in the open items, marked "decided by the project manager"; a worker writes it in its brief or close-out. Never decide what stays with a person: merging a workflow change the merge check sends to a person, releasing to production, spending money, customer data, sign-ins and machine permissions. Ask for those.
8. In a repo with no coordinator run, a hands-on session merges its own finished pull requests into main without asking again. Merge a pull request you did not open only if the owner asks. If the owner says to wait or not to merge, wait. Before merging, check the current head. At least one GitHub check must succeed on it and every other check must succeed or be skipped. Use a merge commit with --match-head-commit <full sha>. The loop alone uses merge-check.sh. Do not run it here or treat "no run records this repo" as a refusal. Only a person merges changes to .github/workflows/ or to deploy or release scripts. If a push to main goes live, leave all merges in that repo to a person. Merging into main there is a release. You may open or refresh the one release pull request from main into prod. Only a person merges it. Never enable auto-merge, push to prod or deploy. Client repos stay read-only. This rule grants no write access. If the repo has a coordinator run, rule 2 applies and only the coordinator merges.
Keep installed hooks, plugins and managed settings active. Never use sudo, force-push or rewrite shared history. Client repos are read-only. Show the owner what will change and ask before deleting or overwriting anyone's files. Get the owner's approval for changes outside the repository or the run's state folder. Use Orca orchestration to message other agents. Keep the Ledger where in use. Confluence sync is opt-in.
If the kit's `zeroe-start-done` marker is absent in `ZEROE_AGENTIC_DIR` (default `~/.zeroe-agentic`), suggest /zeroe-start to the person on first use.
<!-- jscpd:ignore-end -->
