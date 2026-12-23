// @ts-check
import { defineConfig } from "@playwright/test";

export const EXTENSION_ID = "gllcimlannaajggkaenonkfkloncnaee";

// The env the web app runs with, also used to create test users with bin/rails runner. A run logs in about 50 times
// from one IP, so the login rate limit is raised well above that. The app does not boot without an SMTP server and
// sender, nor without a Google OAuth client; the tests send no emails and do not log in with Google, so placeholders
// will do.
export const WEB_APP_ENV = {
  CLIPPY_EXTENSION_ID: EXTENSION_ID,
  LOGIN_RATE_LIMIT: "1000",
  SMTP_ADDRESS: "localhost",
  SMTP_PORT: "1025",
  MAILER_FROM: "Clippy <no-reply@clippy.localhost>",
  GOOGLE_CLIENT_ID: "placeholder-google-client-id",
  GOOGLE_CLIENT_SECRET: "placeholder-google-client-secret",
};
export const WEB_APP_DIR = "../../web";

export default defineConfig({
  testDir: "e2e",
  // *.e2e.js so that Vitest, which picks up *.test.js and *.spec.js, leaves these alone.
  testMatch: "**/*.e2e.js",
  // Each test has its own Chrome profile and user, so tests run in parallel. CI runners have fewer cores.
  fullyParallel: true,
  workers: process.env.CI ? 2 : 4,
  forbidOnly: !!process.env.CI,
  reporter: "list",
  webServer: {
    command: "bin/rails db:prepare && bin/rails server -p 3000",
    cwd: WEB_APP_DIR,
    url: "http://localhost:3000/up",
    env: WEB_APP_ENV,
    reuseExistingServer: !process.env.CI,
    timeout: 120_000,
  },
});
