// Example criterion, pattern "a page shows the right data".
// AC-1: given the seed data, when someone opens the home page, then they see every item.
//
// One file per acceptance criterion, named after its ID in the PRD. The test title starts with
// the ID and says the criterion in words. Replace these examples with the project's own.
import { expect, test } from "@playwright/test";

test("AC-1: the home page lists every seeded item", async ({ page }) => {
  await page.goto("/");

  await expect(page.getByRole("heading", { name: "Items" })).toBeVisible();
  await expect(page.getByRole("link", { name: "First sample item" })).toBeVisible();
  await expect(page.getByRole("link", { name: "Second sample item" })).toBeVisible();
});
