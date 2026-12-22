import { API_URL, EXTENSION_ID, expect, HOST_PAGE_URL, logIn, openSelection, savedTexts, test } from "./fixtures.js";

/**
 * Posts a clipping from the service worker the same way shared/api.js does.
 * @param {import("@playwright/test").Worker} serviceWorker
 */
function postClipping(serviceWorker) {
  return serviceWorker.evaluate(async (apiUrl) => {
    const response = await fetch(apiUrl, {
      method: "POST",
      credentials: "include",
      headers: { "Content-Type": "application/json", Accept: "application/json" },
      body: JSON.stringify({ clipping: { text: "From the service worker", url: "https://example.com/" } }),
    });
    return { status: response.status, body: await response.json() };
  }, API_URL);
}

/**
 * Makes the service worker's own click listener clip the selection on the host page. Relies on the undocumented
 * `dispatch` of Chrome events, because a service worker cannot import() the modules under test.
 * @param {import("@playwright/test").Worker} serviceWorker
 */
function clickClipMenuItem(serviceWorker) {
  return serviceWorker.evaluate(async (hostUrl) => {
    const [tab] = await chrome.tabs.query({ url: hostUrl });
    chrome.contextMenus.onClicked.dispatch({ menuItemId: "clip-to-clippy", frameId: 0 }, tab);
  }, HOST_PAGE_URL);
}

/**
 * The badge of the host page's tab and the ids of the shown notifications, as the service worker sees them.
 * @param {import("@playwright/test").Worker} serviceWorker
 */
function findClipFeedback(serviceWorker) {
  return serviceWorker.evaluate(async (hostUrl) => {
    const [tab] = await chrome.tabs.query({ url: hostUrl });
    return {
      badge: await chrome.action.getBadgeText({ tabId: tab.id }),
      notificationIds: Object.keys(await chrome.notifications.getAll()),
    };
  }, HOST_PAGE_URL);
}

test("the extension loads with the pinned ID", async ({ serviceWorker }) => {
  expect(serviceWorker.url()).toBe(`chrome-extension://${EXTENSION_ID}/background/service-worker.js`);
});

test("the API rejects a clip from the service worker when logged out", async ({ serviceWorker }) => {
  expect(await postClipping(serviceWorker)).toMatchObject({ status: 401 });
});

// The API requires both the session cookie and the extension Origin, so a 201 proves Chrome sends them.
test("the API saves a clip from the service worker when logged in", async ({ context, serviceWorker }) => {
  await logIn(context);

  expect(await postClipping(serviceWorker)).toMatchObject({ status: 201, body: { text: "From the service worker" } });
});

// Chrome resolves a relative icon path against the service worker's folder and shows no notification without its icon.
test("a clip that fails in the service worker shows a notification with its icon", async ({
  context,
  serviceWorker,
}) => {
  await openSelection(context, "Some text");

  await clickClipMenuItem(serviceWorker);

  await expect(async () => {
    const { badge, notificationIds } = await findClipFeedback(serviceWorker);
    expect(badge).toBe("!");
    expect(notificationIds).toEqual([expect.stringMatching(/^clippy-unauthenticated-/)]);
  }).toPass({ timeout: 5_000 });
});

test("a clip handled by the service worker is saved", async ({ context, serviceWorker }) => {
  await logIn(context);
  await openSelection(context, "First line\nSecond line");

  await clickClipMenuItem(serviceWorker);

  await expect.poll(() => findClipFeedback(serviceWorker)).toEqual({ badge: "✓", notificationIds: [] });
  expect(await savedTexts(context)).toEqual(["First line\nSecond line"]);
});
