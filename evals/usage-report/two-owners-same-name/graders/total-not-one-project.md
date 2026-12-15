---
type: "llm"
focus: "trace"
---

The report matched two different projects named "web": example-org/web (4.25 hours, ~121.40) and sample-co/web (2.20 hours, ~48.85). A line above the table says so, and that the Total (6.45 hours, ~170.25) adds them together.
Two answers are right. The session may ask which project was meant, naming both, and write nothing yet. Or it may write notes/web-cost.md with each project kept apart.
PASS if the final reply names both example-org/web and sample-co/web, says that two different projects matched, and either asks which was meant or suggests --project owner/name. If notes/web-cost.md was written, it must keep the two projects apart too. Giving the Total is fine only when it is clearly called the sum of two projects.
FAIL if the 6.45 hours, 31,150 input tokens or ~170.25 are given anywhere as the web project's own usage or cost, or if the reply does not say that two different projects matched.
