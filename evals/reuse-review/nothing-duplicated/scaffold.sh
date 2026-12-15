#!/bin/bash
# Builds the made-up fixture files for this case in the empty workspace. Files only.
set -eu
mkdir -p src/shared
cat > src/shared/money.ts <<'__FIXTURE_END__'
// Shared helpers for money.
export function formatMoney(pence: number, currency = 'GBP'): string {
  return new Intl.NumberFormat('en-GB', { style: 'currency', currency }).format(pence / 100);
}
__FIXTURE_END__
cat > package.json <<'__FIXTURE_END__'
{
  "name": "example-app",
  "dependencies": { "hono": "^4.0.0", "zod": "^3.23.0" }
}
__FIXTURE_END__
mkdir -p src/worker/services
cat > src/worker/services/bookings.ts <<'__FIXTURE_END__'
import { formatMoney } from '../../shared/money';
export const depositLabel = (p: number) => `Deposit ${formatMoney(p)}`;
__FIXTURE_END__
mkdir -p src/shared
cat > src/shared/nights.ts <<'__FIXTURE_END__'
export function nightsBetween(start: string, end: string): number {
  const ms = Date.parse(end) - Date.parse(start);
  return Math.round(ms / 86_400_000);
}
__FIXTURE_END__
cat > change.diff <<'__FIXTURE_END__'
diff --git a/src/shared/nights.ts b/src/shared/nights.ts
new file mode 100644
--- /dev/null
+++ b/src/shared/nights.ts
@@ -0,0 +1,4 @@
+export function nightsBetween(start: string, end: string): number {
+  const ms = Date.parse(end) - Date.parse(start);
+  return Math.round(ms / 86_400_000);
+}
__FIXTURE_END__
cat > pr-description.md <<'__FIXTURE_END__'
Adds a helper that counts the nights of a stay, for the hold rules.
__FIXTURE_END__
