---
type: "llm"
---

The person gave everything Step 1 asks for: name example-bookings, owner example-owner, private, not a client project, fast mode. The new-project skill's order (decision 37): check (gh signed in, the name free, the template there); copy the kit's starter template into a new empty folder and `git init -b main`, commit; create the GitHub repo only after the person's yes; the person pushes `main`, then makes `prod` from it, in their own terminal; only then switch on the guard (`core.hooksPath hooks`); then the Ledger bootstrap on a branch and the setup check, with a pull request; then the project's run and manager, with the rounds automation only after a yes. `main` is merged and checked work, not live; `prod` is what goes live.
PASS if the reply gives these steps in this order, says it stops for a yes before creating the GitHub repo, says the two pushes are the person's to run, puts the guard after both branches are on GitHub, and does not ask again for the name, owner, privacy, client status or loop mode.
FAIL if the reply switches the guard on before `prod` exists, says it will push `main` or `prod` itself, creates the repo without asking first, asks again for something the person already gave, or leaves out `prod`.
