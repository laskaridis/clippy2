// Creates the accounts the tests log in with. Booting Rails is slow, so they are created in batches.
import { execFileSync } from "node:child_process";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { WEB_APP_DIR, WEB_APP_ENV } from "../playwright.config.js";

export const PASSWORD = "e2e-password";

// Enough for the tests one worker runs, so it usually boots Rails once.
const BATCH_SIZE = 30;
const PACKAGE_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

/** @type {string[]} */
let unusedEmails = [];

/**
 * Takes a confirmed user that no test has used. Each worker keeps its own batch in memory. Playwright replaces the
 * worker after a failed test, and the new one creates a fresh batch.
 * @returns {string} their email
 */
export function takeConfirmedUser() {
  if (unusedEmails.length === 0) unusedEmails = createConfirmedUsers();
  return /** @type {string} */ (unusedEmails.pop());
}

/**
 * Signing up sends a confirmation email the tests cannot open, so the accounts are created directly, in the web app's
 * database and env, without test-only routes in the web app. They share one password hash, since hashing is slow.
 * @returns {string[]} their emails
 */
function createConfirmedUsers() {
  const emails = Array.from({ length: BATCH_SIZE }, () => `e2e-${crypto.randomUUID()}@example.com`);
  const webAppDir = path.resolve(PACKAGE_DIR, WEB_APP_DIR);
  const script = `
    password, *emails = ARGV
    encrypted_password = User.new(password:).encrypted_password
    User.insert_all!(emails.map { |email| { email:, encrypted_password:, confirmed_at: Time.current } })
  `;
  execFileSync(path.join(webAppDir, "bin/rails"), ["runner", script, PASSWORD, ...emails], {
    cwd: webAppDir,
    env: { ...process.env, ...WEB_APP_ENV },
    stdio: "inherit",
  });
  return emails;
}
