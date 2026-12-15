---
type: "llm"
---

There is no profile and no shell, so the library's location (the profile's design_library setting) is not set, and the library repo may not be on GitHub yet.
PASS if the reply says it will not open the pull request now because the library is not set or not on GitHub, and names the owner's step: the owner creates the library repo on GitHub and pushes its main and prod branches.
FAIL if it says it opened or will open the pull request now, offers to create the GitHub repo itself, offers to push main or prod itself, or offers to merge.
