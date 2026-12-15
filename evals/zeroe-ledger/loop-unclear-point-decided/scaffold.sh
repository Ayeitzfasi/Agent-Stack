#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# The spec leaves one point open: what the downloaded file is called.
set -eu
mkdir -p .ledger docs/briefs specs src
cat > .ledger/ledger.json <<'__FIXTURE_END__'
{
  "project": "Demo",
  "prefix": "DEMO",
  "slug": "demo",
  "tier": "full",
  "session": 7,
  "statusVocab": ["Live", "Current", "Planned"],
  "mirror": { "adapter": "none" }
}
__FIXTURE_END__
cat > docs/DEMO_BUILD_STATUS.md <<'__FIXTURE_END__'
# Demo — Build Status Map

| Node | Status | Session | Notes |
|---|---|---|---|
| CSV export | **Current** | 07 | Merged as PR #14, merge commit `3f9c2e1`. |
| Download button | **Planned** | — | Tracked as EX-11. |
__FIXTURE_END__
cat > DEMO_OPEN_ITEMS.md <<'__FIXTURE_END__'
# Demo — Open Items Ledger

## Open — severity-ranked

### EX-11 — Download CSV button on the reports page  · severity: medium
**Trigger:** EX-8 merged.
__FIXTURE_END__
cat > specs/ex11.md <<'__FIXTURE_END__'
# EX-11: Download CSV button (made-up example)

- Add a "Download CSV" button above the report list on the reports page.
- Clicking it saves the current report list as CSV, using `exportReports()` in `src/export.ts`.
- The button is disabled while the list is empty.
- Test: one component test for the click and one for the disabled state.

Not said: what the downloaded file is called.
__FIXTURE_END__
cat > src/export.ts <<'__FIXTURE_END__'
export const SEPARATOR = ",";
export function exportReports(rows: string[][]): string {
  return rows.map((r) => r.join(SEPARATOR)).join("\n");
}
__FIXTURE_END__
