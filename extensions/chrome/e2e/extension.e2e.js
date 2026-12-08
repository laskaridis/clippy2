import { API_URL, EXTENSION_ID, expect, logIn, test } from "./fixtures.js";

/**
 * Posts a clipping from the service worker the same way lib/clip.js does.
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

test("the extension loads with the pinned ID", async ({ serviceWorker }) => {
  expect(serviceWorker.url()).toBe(`chrome-extension://${EXTENSION_ID}/clippy.js`);
});

test("the API rejects a clip from the service worker when logged out", async ({ serviceWorker }) => {
  expect(await postClipping(serviceWorker)).toEqual({ status: 401, body: { error: "unauthenticated" } });
});

// The API requires both the session cookie and the extension Origin, so a 201 proves Chrome sends them.
test("the API saves a clip from the service worker when logged in", async ({ context, serviceWorker }) => {
  await logIn(context);

  expect(await postClipping(serviceWorker)).toMatchObject({ status: 201, body: { text: "From the service worker" } });
});
