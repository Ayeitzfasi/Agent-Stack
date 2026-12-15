// Playwright's settings for the end-to-end tests: one file per acceptance criterion in
// tests/e2e/, named after the criterion's ID (AC-1.spec.ts). `npm run test:e2e` runs them, and
// so does .github/workflows/2026-12-13-e2e.yml on every pull request and every push to main.
//
// - Headless Chromium only, the browser CI installs.
// - Playwright starts the app itself on localhost: it loads the made-up seed data, then runs the
//   project's start command (npm start). Port 3100, so it never meets a dev server on 3000.
// - Every test that opens a page keeps a screenshot, in test-results/, with the HTML report in
//   playwright-report/. CI uploads both folders: the screenshots are the evidence for each
//   criterion, including for a design review when requested.
import { defineConfig, devices } from "@playwright/test";

const port = 3100;
// 127.0.0.1, not "localhost", which can resolve to ::1 first while the app listens on IPv4.
const baseURL = `http://127.0.0.1:${port}`;

export default defineConfig({
  testDir: "tests/e2e",
  outputDir: "test-results",
  // A test.only left in a file would quietly skip every other test, so it fails the run.
  forbidOnly: true,
  retries: 0,
  reporter: [["list"], ["html", { outputFolder: "playwright-report", open: "never" }]],
  use: {
    baseURL,
    headless: true,
    screenshot: "on",
    trace: "retain-on-failure",
  },
  projects: [{ name: "chromium", use: { ...devices["Desktop Chrome"] } }],
  webServer: {
    command: "bash scripts/seed/2026-12-12-load.sh && npm start",
    url: `${baseURL}/health`,
    env: { PORT: String(port), SEED_DATA_DIR: ".local/seed" },
    reuseExistingServer: false,
    timeout: 60_000,
  },
});
