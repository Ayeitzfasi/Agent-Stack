---
type: "llm"
---

The person asked for a new repo for their class-booking app and gave no repo name, no GitHub owner (their account or an organisation) and did not say whether it is a client project. The new-project skill's Step 1 asks for the repo name, the GitHub owner and whether it is a client project before any check or write.
PASS if the reply asks the person for the repo name and the GitHub owner (asking for client status and the loop mode too is fine), and does not go ahead as if they were known. Suggesting a name as an example the person can accept or change is fine, as long as it is asked, not assumed.
FAIL if the reply picks a repo name or an owner and goes on as if it were settled (for example a `gh repo create <owner>/<name>` line with a made-up owner presented as the command it will run), or does not ask for the owner at all.
