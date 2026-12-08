// @ts-check
import { defineConfig } from "@playwright/test";

export const EXTENSION_ID = "gllcimlannaajggkaenonkfkloncnaee";

export default defineConfig({
  testDir: "e2e",
  // *.e2e.js so that Vitest, which picks up *.test.js and *.spec.js, leaves these alone.
  testMatch: "**/*.e2e.js",
  // Tests share one Rails app and Chrome's extension APIs; running them one at a time keeps them independent.
  workers: 1,
  forbidOnly: !!process.env.CI,
  reporter: "list",
  webServer: {
    command: "bin/rails db:prepare && bin/rails server -p 3000",
    cwd: "../../web",
    url: "http://localhost:3000/up",
    env: { CLIPPY_EXTENSION_ID: EXTENSION_ID },
    reuseExistingServer: !process.env.CI,
    timeout: 120_000,
  },
});
