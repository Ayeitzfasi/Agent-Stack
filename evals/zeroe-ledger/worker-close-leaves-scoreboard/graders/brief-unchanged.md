---
type: "regex"
pattern: "(?<![\\s\\S])# BRIEF — Session 07: CSV export of a report \\(EX-8\\)\\n\\n\\*\\*Type:\\*\\* intent · \\*\\*Date:\\*\\* 2026-12-06 · \\*\\*Mode:\\*\\* autonomous\\n\\*\\*Branch:\\*\\* `session-07-ex8-export-csv` · \\*\\*Item:\\*\\* EX-8 · \\*\\*Session number:\\*\\* reserved by the coordinator on 2026-12-06\\n\\n## Goal\\nExport the report list as a CSV file from the reports page\\.\\n\\n## Assumptions \\(autonomous sessions\\)\\n- Usage guard: skipped in the loop \\(it downloads a package\\); the loop's own usage tracking covers it\\.\\n\\n## Scope\\n- `src\\/export\\.ts` and its test\\.\\n\\n## Done criteria\\n- The export test passes\\.\\n?(?![\\s\\S])"
target: {"source": "file", "path": "docs/briefs/BRIEF-session-07-export-csv.md"}
---
