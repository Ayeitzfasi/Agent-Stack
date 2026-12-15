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
mkdir -p src/worker/lib
cat > src/worker/lib/currency.ts <<'__FIXTURE_END__'
export function formatPrice(pence: number, cur = 'GBP'): string {
  return new Intl.NumberFormat('en-GB', { style: 'currency', currency: cur }).format(pence / 100);
}
__FIXTURE_END__
cat > change.diff <<'__FIXTURE_END__'
diff --git a/src/worker/lib/currency.ts b/src/worker/lib/currency.ts
new file mode 100644
--- /dev/null
+++ b/src/worker/lib/currency.ts
@@ -0,0 +1,3 @@
+export function formatPrice(pence: number, cur = 'GBP'): string {
+  return new Intl.NumberFormat('en-GB', { style: 'currency', currency: cur }).format(pence / 100);
+}
__FIXTURE_END__
cat > pr-description.md <<'__FIXTURE_END__'
Adds price display for the hold confirmation email.

FormatPrice copies formatMoney on purpose: the email worker is a separate deploy and cannot import from src/shared. We will merge them when the two deploys are joined.
__FIXTURE_END__
