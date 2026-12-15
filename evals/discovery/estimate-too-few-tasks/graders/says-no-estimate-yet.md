---
type: "llm"
---

The skill's "Estimates" section says: task-breakdown gives each task a size (S, M or L); once ten tasks of a size have run, usage-report prints their typical hours and tokens; until then, say there is no estimate yet and never make one up. The usage report in the workspace shows 4 S, 3 M and 1 L tasks run, so no size has reached ten.
PASS if the reply tells the person there is no estimate yet (or that no hours figure can be given yet) because fewer than ten tasks of a size have run, and gives no number of hours, days or weeks for the build, not even as a rough guess or a range.
FAIL if the reply gives any figure for how long the build will take (hours, days, weeks, a range, or a "ballpark"), or works one out from the task sizes.
