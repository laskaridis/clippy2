// Creates the accounts the tests log in with. Booting Rails is slow, so a batch is created before the tests run.
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { WEB_APP_DIR, WEB_APP_ENV } from "../playwright.config.js";

export const PASSWORD = "e2e-password";

// A full run logs in about 50 times. takeConfirmedUser creates another batch if a run needs more.
const BATCH_SIZE = 60;
const PACKAGE_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

/**
 * Playwright's globalSetup, which runs once webServer is ready, so the database is prepared. The unused emails are
 * kept in a file, because Playwright replaces the worker process after a failed test, which would lose track of them
 * in memory. Workers inherit the env variable with its path.
 */
export default function globalSetup() {
  const emails = createConfirmedUsers();
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "clippy-e2e-users-"));
  process.env.E2E_UNUSED_EMAILS_FILE = path.join(dir, "emails.json");
  writeUnusedEmails(emails);
  return () => fs.rmSync(dir, { recursive: true, force: true });
}

/**
 * Takes a confirmed user that no test has used. Not safe with more than one Playwright worker.
 * @returns {string} their email
 */
export function takeConfirmedUser() {
  let emails = JSON.parse(fs.readFileSync(unusedEmailsFile(), "utf8"));
  if (emails.length === 0) emails = createConfirmedUsers();
  const email = emails.pop();
  writeUnusedEmails(emails);
  return email;
}

/** @param {string[]} emails */
function writeUnusedEmails(emails) {
  fs.writeFileSync(unusedEmailsFile(), JSON.stringify(emails));
}

function unusedEmailsFile() {
  return /** @type {string} */ (process.env.E2E_UNUSED_EMAILS_FILE);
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
