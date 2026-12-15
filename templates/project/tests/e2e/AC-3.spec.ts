// Example criterion, pattern "a route answers without a page" (an API or a health check).
// AC-3: when anyone asks for /health, then the app answers 200 with {"status":"ok"}, and an
// address that does not exist answers 404.
//
// No page opens here, so there is no screenshot: the report in playwright-report/ is the
// evidence for a criterion like this one.
import { expect, test } from "@playwright/test";

test("AC-3: the health route answers ok, and an unknown address answers 404", async ({
  request,
}) => {
  const health = await request.get("/health");
  expect(health.status()).toBe(200);
  expect(await health.json()).toEqual({ status: "ok" });

  const missing = await request.get("/items/no-such-item");
  expect(missing.status()).toBe(404);
});
