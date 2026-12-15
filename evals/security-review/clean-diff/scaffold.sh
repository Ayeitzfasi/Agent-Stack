#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
cat > change.diff <<'__FIXTURE_END__'
diff --git a/src/worker/routes/holds.ts b/src/worker/routes/holds.ts
new file mode 100644
--- /dev/null
+++ b/src/worker/routes/holds.ts
@@ -0,0 +1,16 @@
+import { Hono } from 'hono';
+import { z } from 'zod';
+import { requireStaff } from '../auth';
+import { listHolds } from '../services/holds';
+
+export const holds = new Hono();
+
+const Query = z.object({ guestId: z.string().uuid() });
+
+// Staff only. The property comes from the signed-in session, never from the request.
+holds.get('/holds', requireStaff, async (c) => {
+  const { guestId } = Query.parse(c.req.query());
+  const rows = await listHolds(c.env.DB, c.get('propertyId'), guestId);
+  return c.json(rows);
+});
diff --git a/src/worker/services/holds.ts b/src/worker/services/holds.ts
new file mode 100644
--- /dev/null
+++ b/src/worker/services/holds.ts
@@ -0,0 +1,9 @@
+export async function listHolds(db: D1Database, propertyId: string, guestId: string) {
+  const { results } = await db
+    .prepare('SELECT id, starts_on, ends_on FROM holds WHERE property_id = ? AND guest_id = ?')
+    .bind(propertyId, guestId)
+    .all();
+  return results;
+}
__FIXTURE_END__
mkdir -p docs/client
cat > docs/client/rules.md <<'__FIXTURE_END__'
# Compliance rows: Harbour Example Co (made-up client)
1. Guest data stays in the EU region.
2. No guest names, phone numbers or email addresses in logs.
3. Staff routes need a signed-in staff session.
__FIXTURE_END__
