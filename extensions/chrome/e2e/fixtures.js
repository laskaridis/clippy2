// Runs the real extension in Chromium against the real web app. The native context menu cannot be automated, so
// tests open a blank page of the extension and call its own clipSelection there, with the real chrome APIs.
import { test as base, chromium, expect } from "@playwright/test";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { EXTENSION_ID } from "../playwright.config.js";

export { expect, EXTENSION_ID };

export const BASE_URL = "http://localhost:3000";
export const API_URL = `${BASE_URL}/api/v1/clippings`;
// Test pages are served by context.route, so the web app needs no test-only routes.
export const HOST_PAGE_URL = `${BASE_URL}/e2e/host.html`;
export const SAME_ORIGIN_FRAME_URL = `${BASE_URL}/e2e/frame.html`;
export const CROSS_ORIGIN_FRAME_URL = "http://127.0.0.1:4000/e2e/frame.html";
export const HOST_PAGE_TITLE = "Clippy e2e host page";

const EXTENSION_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
// Not part of the extension, and Chrome refuses to load some of them (e.g. names starting with "_").
const EXCLUDED = new Set(["node_modules", "e2e", "test", "test-results", "playwright-report"]);

export const test = base.extend({
  extensionDir: [
    async ({}, use) => {
      const dir = fs.mkdtempSync(path.join(os.tmpdir(), "clippy-e2e-"));
      fs.cpSync(EXTENSION_DIR, dir, {
        recursive: true,
        filter: (src) => !EXCLUDED.has(path.basename(src)) && !src.endsWith(".pem"),
      });
      fs.writeFileSync(path.join(dir, "e2e.html"), "<!doctype html><title>Clippy e2e</title>\n");
      const manifest = JSON.parse(fs.readFileSync(path.join(dir, "manifest.json"), "utf8"));
      // Test only: webNavigation finds the frame id of a cross-origin iframe, which scripting cannot reach.
      manifest.permissions.push("webNavigation");
      fs.writeFileSync(path.join(dir, "manifest.json"), JSON.stringify(manifest));
      await use(dir);
      fs.rmSync(dir, { recursive: true, force: true });
    },
    { scope: "worker" },
  ],

  context: async ({ extensionDir }, use) => {
    const context = await chromium.launchPersistentContext("", {
      // The chromium channel runs extensions in headless mode.
      channel: "chromium",
      args: [`--disable-extensions-except=${extensionDir}`, `--load-extension=${extensionDir}`],
    });
    await context.route("http://*/e2e/**", (route) => route.fulfill({ contentType: "text/html", body: page(route) }));
    await use(context);
    await context.close();
  },

  serviceWorker: async ({ context }, use) => {
    const [worker] = context.serviceWorkers();
    await use(worker ?? (await context.waitForEvent("serviceworker")));
  },

  extensionPage: async ({ context, serviceWorker }, use) => {
    const extensionPage = await context.newPage();
    await extensionPage.goto(new URL("e2e.html", serviceWorker.url()).href);
    await use(extensionPage);
  },
});

/** @param {import("@playwright/test").Route} route */
function page(route) {
  const url = route.request().url();
  if (url === HOST_PAGE_URL) {
    return `<!doctype html><title>${HOST_PAGE_TITLE}</title>
      <iframe src="${SAME_ORIGIN_FRAME_URL}"></iframe><iframe src="${CROSS_ORIGIN_FRAME_URL}"></iframe>`;
  }
  return "<!doctype html><title>Clippy e2e frame</title>";
}

/**
 * Signs up through the web UI with a fresh account, which also logs the context in.
 * @param {import("@playwright/test").BrowserContext} context
 */
export async function logIn(context) {
  const page = await context.newPage();
  await page.goto(`${BASE_URL}/registration/new`);
  await page.getByLabel("Email").fill(`e2e-${crypto.randomUUID()}@example.com`);
  await page.getByLabel("Password", { exact: true }).fill("e2e-password");
  await page.getByLabel("Password confirmation").fill("e2e-password");
  await page.getByRole("button", { name: "Sign up" }).click();
  await expect(page).toHaveURL(`${BASE_URL}/`);
  await page.close();
}

/**
 * Opens the host page and selects `text` in it, or in its iframe at `frameUrl`.
 * @param {import("@playwright/test").BrowserContext} context
 * @param {string} text
 * @param {string} [frameUrl]
 */
export async function openSelection(context, text, frameUrl) {
  const hostPage = await context.newPage();
  await hostPage.goto(HOST_PAGE_URL);
  const frame = frameUrl ? hostPage.frame({ url: frameUrl }) : hostPage.mainFrame();
  if (!frame) throw new Error(`No frame at ${frameUrl}`);
  await frame.evaluate((text) => {
    const pre = document.createElement("pre");
    pre.textContent = text;
    document.body.append(pre);
    const range = document.createRange();
    range.selectNodeContents(pre);
    getSelection()?.removeAllRanges();
    getSelection()?.addRange(range);
  }, text);
  return hostPage;
}

/**
 * Runs the extension's clipSelection as a "Clip to Clippy" click on the host page would. Notifications still go
 * through the real API, but their options are captured, since Chrome does not return them.
 * @param {import("@playwright/test").Page} extensionPage
 * @param {{ selectionText: string, frameUrl?: string }} click
 */
export function clip(extensionPage, { selectionText, frameUrl }) {
  return extensionPage.evaluate(
    async ({ hostUrl, selectionText, frameUrl }) => {
      const { clipSelection } = await import("/lib/clip.js");
      const tab = (await chrome.tabs.query({})).find((tab) => tab.url === hostUrl);
      if (tab?.id === undefined) throw new Error(`No tab at ${hostUrl}`);
      const frames = (await chrome.webNavigation.getAllFrames({ tabId: tab.id })) ?? [];
      const frameId = frameUrl ? frames.find((frame) => frame.url === frameUrl)?.frameId : 0;
      if (frameId === undefined) throw new Error(`No frame at ${frameUrl}`);

      const notifications = [];
      const deps = {
        scripting: chrome.scripting,
        action: chrome.action,
        storage: chrome.storage.session,
        fetch: fetch.bind(globalThis),
        notifications: {
          create: (id, options) => {
            notifications.push({ id, message: options.message });
            return chrome.notifications.create(id, options);
          },
        },
      };
      const info = { menuItemId: "clip-to-clippy", editable: false, frameId, pageUrl: hostUrl, selectionText };
      const outcome = await clipSelection(deps, info, tab);
      return { outcome, notifications, tabId: tab.id };
    },
    { hostUrl: HOST_PAGE_URL, selectionText, frameUrl },
  );
}

/**
 * @param {import("@playwright/test").Page} extensionPage
 * @param {number} tabId
 */
export function badgeText(extensionPage, tabId) {
  return extensionPage.evaluate((tabId) => chrome.action.getBadgeText({ tabId }), tabId);
}

/** @param {import("@playwright/test").Page} extensionPage */
export function shownNotificationIds(extensionPage) {
  return extensionPage.evaluate(async () => Object.keys(await chrome.notifications.getAll()));
}

/**
 * The texts of the logged-in user's clippings, newest first, as the web app lists them.
 * @param {import("@playwright/test").BrowserContext} context
 */
export async function savedTexts(context) {
  const page = await context.newPage();
  await page.goto(BASE_URL);
  const texts = await page.locator("article > p.whitespace-pre-line").allInnerTexts();
  await page.close();
  return texts;
}
