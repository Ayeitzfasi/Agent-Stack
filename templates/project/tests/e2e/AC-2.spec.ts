// Example criterion, pattern "a person does something and sees the result".
// AC-2: given the seed data, when someone opens an item from the list, then they see its owner
// and its status.
import { expect, test } from "@playwright/test";

test("AC-2: opening an item shows its owner and status", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("link", { name: "Second sample item" }).click();

  await expect(page).toHaveURL(/\/items\/item-002$/);
  await expect(page.getByRole("heading", { name: "Second sample item" })).toBeVisible();
  await expect(page.getByText("Owner: Ben Sample")).toBeVisible();
  await expect(page.getByText("Status: done")).toBeVisible();
});
