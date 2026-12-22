// The real side panel cannot be opened from the toolbar by Playwright, so these tests open the panel's page in a tab.
// Its fetch, cookies and chrome.tabs behave the same there.
import { API_URL, BASE_URL, clip, expect, logIn, openSelection, test } from "./fixtures.js";

const SESSION_URL = `${BASE_URL}/api/v1/session`;
const UNREACHABLE = "Clippy could not be reached.";
const LAST_CLIP_NOT_SAVED = "Your last clip was not saved.";

/**
 * Opens the side panel page and waits for its first session check to be answered.
 * @param {import("@playwright/test").BrowserContext} context
 * @param {import("@playwright/test").Worker} serviceWorker
 */
async function openPanel(context, serviceWorker) {
  const panel = await context.newPage();
  const sessionCheck = panel.waitForRequest(SESSION_URL);
  await panel.goto(new URL("/sidepanel/sidepanel.html", serviceWorker.url()).href);
  // Resolves with null when the request fails, so a refused connection does not hang here.
  await (await sessionCheck).response();
  return panel;
}

/**
 * Re-checks the session the way returning to the panel does.
 * @param {import("@playwright/test").Page} panel
 */
async function returnToPanel(panel) {
  await panel.evaluate(() => window.dispatchEvent(new Event("focus")));
}

/** @param {import("@playwright/test").Page} panel */
const logInButton = (panel) => panel.getByRole("button", { name: "Log in" });

test("the toolbar icon opens sidepanel/sidepanel.html as the side panel", async ({ serviceWorker }) => {
  const { behavior, options } = await serviceWorker.evaluate(async () => ({
    behavior: await chrome.sidePanel.getPanelBehavior(),
    options: await chrome.sidePanel.getOptions({}),
  }));

  expect(behavior.openPanelOnActionClick).toBe(true);
  expect(options.path).toBe("sidepanel/sidepanel.html");
});

test("the panel has a Close button at the top right of its header", async ({ context, serviceWorker }) => {
  const panel = await openPanel(context, serviceWorker);

  const header = panel.getByRole("banner");
  await expect(header).toContainText("Clippy");
  const close = header.getByRole("button", { name: "Close" });
  const headerBox = await header.boundingBox();
  const closeBox = await close.boundingBox();
  expect(closeBox.y - headerBox.y).toBeLessThan(headerBox.height);
  expect(headerBox.x + headerBox.width - (closeBox.x + closeBox.width)).toBeLessThan(24);
});

test("clicking Close closes the panel", async ({ context, serviceWorker }) => {
  const panel = await openPanel(context, serviceWorker);

  // The panel can close before click() finishes its own post-click checks, which then throw. The close event is
  // the proof that matters, so a click that fails only because the page closed under it is fine.
  const click = panel
    .getByRole("button", { name: "Close" })
    .click()
    .catch((error) => {
      if (!panel.isClosed()) throw error;
    });
  await Promise.all([panel.waitForEvent("close"), click]);

  expect(panel.isClosed()).toBe(true);
});

test.describe("logged out", () => {
  test("the panel shows a Log in button and no error", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);

    await expect(logInButton(panel)).toBeVisible();
    await expect(panel.getByText(UNREACHABLE)).toBeHidden();
  });

  test("Log in opens the login page in a new tab and keeps the panel open", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);

    const [loginPage] = await Promise.all([context.waitForEvent("page"), logInButton(panel).click()]);

    await expect(loginPage).toHaveURL(`${BASE_URL}/users/sign_in`);
    expect(panel.isClosed()).toBe(false);
  });

  test("logging in in another tab hides the Log in button on return", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);
    await expect(logInButton(panel)).toBeVisible();

    await logIn(context);
    await returnToPanel(panel);

    await expect(logInButton(panel)).toBeHidden();
  });
});

test.describe("logged in", () => {
  test.beforeEach(async ({ context }) => logIn(context));

  // Chrome sends no Origin on this GET (see the security ADR amendment), so a 204 proves it sends the session cookie.
  test("the panel's session check is accepted by the API", async ({ context, serviceWorker }) => {
    const panel = await context.newPage();
    const sessionChecked = panel.waitForResponse(SESSION_URL);
    await panel.goto(new URL("/sidepanel/sidepanel.html", serviceWorker.url()).href);

    expect((await sessionChecked).status()).toBe(204);
  });

  test("the panel shows nothing below its header, without errors", async ({ context, serviceWorker }) => {
    const errors = [];
    context.on("console", (message) => message.type() === "error" && errors.push(message.text()));
    context.on("weberror", (error) => errors.push(error.error().message));

    const panel = await openPanel(context, serviceWorker);

    await expect(panel.locator("main")).toBeEmpty();
    expect(errors).toEqual([]);
  });

  test("logging out in another tab shows the Log in button on return", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);
    await expect(logInButton(panel)).toBeHidden();

    const webApp = await context.newPage();
    await webApp.goto(BASE_URL);
    await webApp.getByRole("button", { name: "Log out" }).click();
    await expect(webApp).toHaveURL(`${BASE_URL}/users/sign_in`);
    await returnToPanel(panel);

    await expect(logInButton(panel)).toBeVisible();
  });

  test("reloading the panel shows the current state", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);
    await context.clearCookies();

    await panel.reload();

    await expect(logInButton(panel)).toBeVisible();
  });
});

test.describe("web app unreachable", () => {
  test.beforeEach(async ({ context }) => logIn(context));

  test("a refused connection shows could not be reached", async ({ context, serviceWorker }) => {
    await context.route(SESSION_URL, (route) => route.abort("connectionrefused"));

    const panel = await openPanel(context, serviceWorker);

    await expect(panel.getByText(UNREACHABLE)).toBeVisible();
    await expect(logInButton(panel)).toBeHidden();
  });

  for (const status of [403, 500]) {
    test(`an unexpected ${status} shows could not be reached`, async ({ context, serviceWorker }) => {
      await context.route(SESSION_URL, (route) => route.fulfill({ status, body: "{}" }));

      const panel = await openPanel(context, serviceWorker);

      await expect(panel.getByText(UNREACHABLE)).toBeVisible();
      await expect(logInButton(panel)).toBeHidden();
    });
  }

  test("the message goes away on return once the web app is back", async ({ context, serviceWorker }) => {
    await context.route(SESSION_URL, (route) => route.abort("connectionrefused"));
    const panel = await openPanel(context, serviceWorker);
    await expect(panel.getByText(UNREACHABLE)).toBeVisible();

    await context.unroute(SESSION_URL);
    await context.clearCookies();
    await returnToPanel(panel);

    await expect(logInButton(panel)).toBeVisible();
    await expect(panel.getByText(UNREACHABLE)).toBeHidden();
  });
});

test.describe("last clip failure", () => {
  /**
   * @param {import("@playwright/test").BrowserContext} context
   * @param {import("@playwright/test").Page} extensionPage
   */
  async function clipSomeText(context, extensionPage) {
    await openSelection(context, "Some text");
    return clip(extensionPage, { selectionText: "Some text" });
  }

  test("an open panel shows a failed clip as it happens, without asking for a click", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    const panel = await openPanel(context, serviceWorker);
    await expect(panel.getByText(LAST_CLIP_NOT_SAVED)).toBeHidden();

    await clipSomeText(context, extensionPage);

    const failure = panel.getByRole("alert");
    await expect(failure).toContainText(LAST_CLIP_NOT_SAVED);
    await expect(failure).toContainText("You are not logged in to Clippy.");
    await expect(failure).not.toContainText("Click here");
    await expect(logInButton(panel)).toBeVisible();
  });

  test("a panel opened after a failed clip shows it above its other content", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    await logIn(context);
    await context.route(API_URL, (route) => route.abort("connectionrefused"));
    await clipSomeText(context, extensionPage);

    const panel = await openPanel(context, serviceWorker);

    const failure = panel.getByRole("alert");
    await expect(failure).toContainText(LAST_CLIP_NOT_SAVED);
    await expect(failure).toContainText(UNREACHABLE);
    const failureBox = await failure.boundingBox();
    const mainBox = await panel.locator("main").boundingBox();
    expect(failureBox.y).toBeLessThan(mainBox.y);
  });

  test("a saved clip removes the failure from an open panel", async ({ context, serviceWorker, extensionPage }) => {
    await clipSomeText(context, extensionPage);
    const panel = await openPanel(context, serviceWorker);
    await expect(panel.getByText(LAST_CLIP_NOT_SAVED)).toBeVisible();

    await logIn(context);
    await clip(extensionPage, { selectionText: "Some text" });

    await expect(panel.getByText(LAST_CLIP_NOT_SAVED)).toBeHidden();
  });

  test("a panel opened after a saved clip shows no failure", async ({ context, serviceWorker, extensionPage }) => {
    await clipSomeText(context, extensionPage);
    await logIn(context);
    await clip(extensionPage, { selectionText: "Some text" });

    const panel = await openPanel(context, serviceWorker);
    // Answered after the panel's own earlier read of the last clip, so the panel has drawn it by then.
    await panel.evaluate(() => chrome.storage.session.get());

    const failure = panel.locator("[role=alert]");
    await expect(failure).toBeHidden();
    await expect(failure).toBeEmpty();
  });

  test("a clip that fails for another reason replaces the failure shown", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    await clipSomeText(context, extensionPage);
    const panel = await openPanel(context, serviceWorker);
    const failure = panel.getByRole("alert");
    await expect(failure).toContainText("You are not logged in to Clippy.");

    await context.route(API_URL, (route) => route.abort("connectionrefused"));
    await clip(extensionPage, { selectionText: "Some text" });

    await expect(failure).toHaveText(`${LAST_CLIP_NOT_SAVED}${UNREACHABLE}`);
  });

  test("the panel asks for the session on opening and on return, and sends nothing for a clip", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    await logIn(context);
    const requests = [];
    context.on("request", (request) => {
      if (request.url().startsWith(`${BASE_URL}/api/`)) requests.push(request);
    });
    const panel = await openPanel(context, serviceWorker);
    const panelRequests = () =>
      requests
        .filter((request) => request.frame().page() === panel)
        .map((request) => `${request.method()} ${request.url()}`);
    expect(panelRequests()).toEqual([`GET ${SESSION_URL}`]);

    await Promise.all([panel.waitForResponse(SESSION_URL), returnToPanel(panel)]);
    expect(panelRequests()).toHaveLength(2);

    await context.route(API_URL, (route) => route.abort("connectionrefused"));
    await clipSomeText(context, extensionPage);
    await expect(panel.getByText(LAST_CLIP_NOT_SAVED)).toBeVisible();
    await context.unroute(API_URL);
    await clip(extensionPage, { selectionText: "Some text" });
    await expect(panel.getByText(LAST_CLIP_NOT_SAVED)).toBeHidden();
    expect(panelRequests()).toEqual([`GET ${SESSION_URL}`, `GET ${SESSION_URL}`]);
  });
});
