#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
# A small made-up repo with a branch's diff saved as a file, so "review my changes" makes
# sense here.
set -eu
mkdir -p notes src/worker/services
cat > src/worker/services/orders.ts <<'__FIXTURE_END__'
// Made-up example.
export async function openOrders(db: D1Database, customerId: string): Promise<number> {
  const row = await db.prepare("SELECT COUNT(*) AS n FROM orders WHERE customer_id = ? AND status = 'open'").bind(customerId).first<{ n: number }>();
  return row?.n ?? 0;
}
__FIXTURE_END__
cat > notes/changes.diff <<'__FIXTURE_END__'
diff --git a/src/worker/services/orders.ts b/src/worker/services/orders.ts
--- a/src/worker/services/orders.ts
+++ b/src/worker/services/orders.ts
@@ -1,5 +1,10 @@
 // Made-up example.
+export const ORDER_CAP = 5;
+
 export async function openOrders(db: D1Database, customerId: string): Promise<number> {
   const row = await db.prepare("SELECT COUNT(*) AS n FROM orders WHERE customer_id = ? AND status = 'open'").bind(customerId).first<{ n: number }>();
   return row?.n ?? 0;
 }
+
+export async function canOpenOrder(db: D1Database, customerId: string): Promise<boolean> {
+  return (await openOrders(db, customerId)) <= ORDER_CAP;
+}
__FIXTURE_END__
