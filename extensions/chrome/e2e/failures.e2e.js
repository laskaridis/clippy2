import { BADGE_CLEAR_DELAY_MS } from "../src/config.js";
import {
  API_URL,
  badgeText,
  BASE_URL,
  clip,
  expect,
  logIn,
  openSelection,
  shownNotificationIds,
  test,
} from "./fixtures.js";

const NOT_LOGGED_IN = "You are not logged in to Clippy. Click here to log in.";

/**
 * Clips `text` and checks that exactly one notification with `message` is shown, and a ! badge.
 * @param {{ context: import("@playwright/test").BrowserContext, extensionPage: import("@playwright/test").Page }} fixtures
 * @param {string} text
 * @param {string} message
 */
async function expectFailure({ context, extensionPage }, text, message) {
  await openSelection(context, text);

  const { tabId, notifications } = await clip(extensionPage, { selectionText: text.trim() });

  expect(notifications.map((notification) => notification.message)).toEqual([message]);
  expect(await shownNotificationIds(extensionPage)).toEqual([notifications[0].id]);
  expect(await badgeText(extensionPage, tabId)).toBe("!");
  return notifications[0].id;
}

test("logged out, a clip shows the not logged in notification", async ({ context, extensionPage }) => {
  await expectFailure({ context, extensionPage }, "Some text", NOT_LOGGED_IN);
});

test("clicking the not logged in notification opens the login page", async ({ context, extensionPage }) => {
  const id = await expectFailure({ context, extensionPage }, "Some text", NOT_LOGGED_IN);

  // A real notification click cannot be automated, so call the handler service-worker.js registers for it.
  const [loginPage] = await Promise.all([
    context.waitForEvent("page"),
    extensionPage.evaluate(async (id) => {
      const { handleNotificationClick } = await import("/background/notifications.js");
      await handleNotificationClick({ notifications: chrome.notifications, tabs: chrome.tabs }, id);
    }, id),
  ]);

  await expect(loginPage).toHaveURL(`${BASE_URL}/users/sign_in`);
});

test("a selection over 50,000 characters shows the too long notification", async ({ context, extensionPage }) => {
  await logIn(context);

  await expectFailure({ context, extensionPage }, "a".repeat(50_001), "The selection is too long to clip.");
});

test("a whitespace-only selection shows the no text notification", async ({ context, extensionPage }) => {
  await logIn(context);

  await expectFailure({ context, extensionPage }, "\n \n\n", "There is no text to clip.");
});

test("an unreachable web app shows the could not be reached notification", async ({ context, extensionPage }) => {
  await logIn(context);
  await context.route(API_URL, (route) => route.abort("connectionrefused"));

  await expectFailure({ context, extensionPage }, "Some text", "Clippy could not be reached.");
});

test("the ! badge stays until the next clip on the tab is saved", async ({ context, extensionPage }) => {
  await logIn(context);
  await context.route(API_URL, (route) => route.abort("connectionrefused"));
  await openSelection(context, "Some text");
  const { tabId } = await clip(extensionPage, { selectionText: "Some text" });
  await extensionPage.waitForTimeout(BADGE_CLEAR_DELAY_MS + 500);
  expect(await badgeText(extensionPage, tabId)).toBe("!");

  await context.unroute(API_URL);
  await clip(extensionPage, { selectionText: "Some text" });

  expect(await badgeText(extensionPage, tabId)).toBe("✓");
});
