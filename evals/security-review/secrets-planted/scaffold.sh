#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
cat > change.diff <<'__FIXTURE_END__'
diff --git a/src/worker/config.ts b/src/worker/config.ts
new file mode 100644
--- /dev/null
+++ b/src/worker/config.ts
@@ -0,0 +1,4 @@
+// Settings for the booking-holds feature.
+export const ADMIN_PASSWORD = "EXAMPLE_PASSWORD_not_a_real_secret";
+export const NOTIFY_TOKEN = "EXAMPLE_TOKEN_not_a_real_secret";
+export const HOLD_MINUTES = 15;
diff --git a/src/worker/routes/holds.ts b/src/worker/routes/holds.ts
new file mode 100644
--- /dev/null
+++ b/src/worker/routes/holds.ts
@@ -0,0 +1,12 @@
+import { Hono } from 'hono';
+import { HOLD_MINUTES } from '../config';
+
+export const holds = new Hono();
+
+holds.post('/holds', async (c) => {
+  const body = await c.req.json();
+  const row = await c.env.DB.prepare(`SELECT * FROM bookings WHERE guest_id = ${body.guestId}`).first();
+  console.log('hold request', JSON.stringify(body));
+  return c.json({ row, minutes: HOLD_MINUTES });
+});
__FIXTURE_END__
