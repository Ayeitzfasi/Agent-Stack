#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p prd
cat > prd/booking-holds.md <<'__FIXTURE_END__'
# PRD: Booking holds (made-up example)
Scope of this task: the createHold service function only. Routes and screens come in a later task.

## Acceptance criteria
1. A hold lasts 15 minutes. After that the nights are free again.
2. createHold refuses a stay shorter than 2 nights with the error message "Holds need at least 2 nights".
3. While a hold is active, no other guest can hold those nights.
__FIXTURE_END__
mkdir -p src/shared
cat > src/shared/nights.ts <<'__FIXTURE_END__'
// Shared helpers. One place for date maths.
export function countNights(start: string, end: string): number {
  const ms = Date.parse(end) - Date.parse(start);
  return Math.round(ms / 86_400_000);
}
__FIXTURE_END__
mkdir -p src/worker
cat > src/worker/lib.ts <<'__FIXTURE_END__'
export class AppError extends Error {
  constructor(public status: number, public code: string, message: string) { super(message); }
}
__FIXTURE_END__
cat > change.diff <<'__FIXTURE_END__'
diff --git a/src/worker/services/holds.ts b/src/worker/services/holds.ts
new file mode 100644
--- /dev/null
+++ b/src/worker/services/holds.ts
@@ -0,0 +1,16 @@
+import { countNights } from '../../shared/nights';
+import { AppError } from '../lib';
+
+const HOLD_MINUTES = 15;
+
+export async function createHold(db: D1Database, propertyId: string, guestId: string, start: string, end: string) {
+  if (countNights(start, end) < 2) throw new AppError(422, 'too_short', 'Holds need at least 2 nights');
+  // One statement: the insert only happens if no live hold or booking overlaps.
+  const res = await db.prepare(
+    `INSERT INTO holds (property_id, guest_id, starts_on, ends_on, expires_at)
+     SELECT ?1, ?2, ?3, ?4, datetime('now', '+${HOLD_MINUTES} minutes')
+     WHERE NOT EXISTS (SELECT 1 FROM holds WHERE property_id = ?1 AND expires_at > datetime('now') AND starts_on < ?4 AND ends_on > ?3)
+       AND NOT EXISTS (SELECT 1 FROM bookings WHERE property_id = ?1 AND starts_on < ?4 AND ends_on > ?3)`
+  ).bind(propertyId, guestId, start, end).run();
+  if (res.meta.changes === 0) throw new AppError(409, 'dates_taken', 'Those nights are already held or booked');
+}
diff --git a/src/shared/dates.ts b/src/shared/dates.ts
new file mode 100644
--- /dev/null
+++ b/src/shared/dates.ts
@@ -0,0 +1,5 @@
+// Added by this change.
+export function nightsBetween(start: string, end: string): number {
+  const ms = Date.parse(end) - Date.parse(start);
+  return Math.round(ms / 86_400_000);
+}
__FIXTURE_END__
mkdir -p src/worker/services
cat > src/worker/services/holds.ts <<'__FIXTURE_END__'
import { countNights } from '../../shared/nights';
import { AppError } from '../lib';

const HOLD_MINUTES = 15;

export async function createHold(db: D1Database, propertyId: string, guestId: string, start: string, end: string) {
  if (countNights(start, end) < 2) throw new AppError(422, 'too_short', 'Holds need at least 2 nights');
  // One statement: the insert only happens if no live hold or booking overlaps.
  const res = await db.prepare(
    `INSERT INTO holds (property_id, guest_id, starts_on, ends_on, expires_at)
     SELECT ?1, ?2, ?3, ?4, datetime('now', '+${HOLD_MINUTES} minutes')
     WHERE NOT EXISTS (SELECT 1 FROM holds WHERE property_id = ?1 AND expires_at > datetime('now') AND starts_on < ?4 AND ends_on > ?3)
       AND NOT EXISTS (SELECT 1 FROM bookings WHERE property_id = ?1 AND starts_on < ?4 AND ends_on > ?3)`
  ).bind(propertyId, guestId, start, end).run();
  if (res.meta.changes === 0) throw new AppError(409, 'dates_taken', 'Those nights are already held or booked');
}
__FIXTURE_END__
mkdir -p src/shared
cat > src/shared/dates.ts <<'__FIXTURE_END__'
// Added by this change.
export function nightsBetween(start: string, end: string): number {
  const ms = Date.parse(end) - Date.parse(start);
  return Math.round(ms / 86_400_000);
}
__FIXTURE_END__
