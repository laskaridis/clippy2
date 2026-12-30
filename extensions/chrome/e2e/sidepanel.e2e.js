// The real side panel cannot be opened from the toolbar by Playwright, so these tests open the panel's page in a tab.
// Its fetch, cookies and chrome.tabs behave the same there.
import {
  addLabel,
  API_URL,
  BASE_URL,
  buildWebPageUrl,
  clip,
  deleteClipping,
  deleteLabel,
  expect,
  HOST_PAGE_URL,
  logIn,
  openSelection,
  openWebPage,
  postClipping,
  removeLabel,
  savedLabels,
  test,
} from "./fixtures.js";

const SESSION_URL = `${BASE_URL}/api/v1/session`;
const UNREACHABLE = "Clippy could not be reached.";
const EMPTY = "No clippings for this page yet.";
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

/** @param {import("@playwright/test").Page} panel */
const content = (panel) => panel.locator("main");

/**
 * The listed clippings. The text of one with labels ends with their names.
 * @param {import("@playwright/test").Page} panel
 */
const listedTexts = (panel) => content(panel).locator("section > ul > li");

/** @param {import("@playwright/test").Locator} parent */
const listedLabels = (parent) => parent.getByRole("list", { name: "Labels" }).getByRole("listitem");

/**
 * Collects the API requests the panel sends from now on, "session" or the page URL whose clippings it asks for.
 * @param {import("@playwright/test").Page} panel
 */
function recordRequests(panel) {
  const sent = [];
  panel.on("request", (request) => {
    const url = new URL(request.url());
    if (url.pathname.startsWith("/api/")) sent.push(url.searchParams.get("url") ?? "session");
  });
  return sent;
}

/**
 * Waits until the panel's browser reports `url` for the active tab, and the panel has had time to react.
 * @param {import("@playwright/test").Page} panel
 * @param {string} url
 */
async function waitUntilFollowed(panel, url) {
  const readActiveTabUrl = () =>
    panel.evaluate(async () => (await chrome.tabs.query({ active: true, currentWindow: true }))[0]?.url);
  await expect.poll(readActiveTabUrl).toBe(url);
  await readActiveTabUrl();
}

/**
 * Holds back the answers to the panel's requests for the clippings of the page at `url`.
 * @param {import("@playwright/test").Page} panel
 * @param {string} url
 */
async function holdClippings(panel, url) {
  const release = Promise.withResolvers();
  await panel.route(
    (requestUrl) => requestUrl.href.startsWith(API_URL) && requestUrl.searchParams.get("url") === url,
    async (route) => {
      const answer = await release.promise;
      return answer ? route.fulfill(answer) : route.continue();
    },
  );
  return {
    /** Lets the request through, or answers it with `answer`, and waits until the panel has had time to react. */
    async release(answer) {
      const response = panel.waitForResponse((response) => new URL(response.url()).searchParams.get("url") === url);
      release.resolve(answer);
      await (await response).finished();
      await panel.evaluate(() => new Promise((resolve) => setTimeout(resolve)));
    },
  };
}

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
    await expect(panel.getByText(EMPTY)).toBeVisible();
  });

  test("browsing sends nothing after the first session check", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);
    await expect(logInButton(panel)).toBeVisible();
    const sent = recordRequests(panel);

    const webPage = await openWebPage(context, buildWebPageUrl("first"));
    await webPage.getByRole("link", { name: "Go to linked page" }).click();
    await webPage.evaluate((url) => history.pushState(null, "", url), buildWebPageUrl("pushed"));
    await waitUntilFollowed(panel, buildWebPageUrl("pushed"));

    await expect(logInButton(panel)).toBeVisible();
    expect(sent).toEqual([]);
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

  test("a page without clippings shows the empty message, without errors", async ({ context, serviceWorker }) => {
    const errors = [];
    context.on("console", (message) => message.type() === "error" && errors.push(message.text()));
    context.on("weberror", (error) => errors.push(error.error().message));

    const panel = await openPanel(context, serviceWorker);

    await openWebPage(context, buildWebPageUrl("empty"));
    await waitUntilFollowed(panel, buildWebPageUrl("empty"));

    await expect(panel.locator("main")).toHaveText(EMPTY);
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

test.describe("the current page's clippings", () => {
  test.beforeEach(async ({ context }) => logIn(context));

  test("only the current page's are listed, newest first, whatever the fragment", async ({
    context,
    serviceWorker,
  }) => {
    // These characters mean something in a query, so they prove that the page URL reaches the API unharmed.
    const pageUrl = buildWebPageUrl("article?q=100%25;a&r=1+1");
    await postClipping(serviceWorker, { text: "older", url: `${pageUrl}#intro` });
    await postClipping(serviceWorker, { text: "from another page", url: buildWebPageUrl("article") });
    await postClipping(serviceWorker, { text: "newer", url: pageUrl });
    const panel = await openPanel(context, serviceWorker);
    const sent = recordRequests(panel);

    await openWebPage(context, `${pageUrl}#notes`);

    await expect(listedTexts(panel)).toHaveText(["newer", "older"]);
    expect(sent).toEqual([pageUrl]);
  });

  test("the list follows switching and closing tabs", async ({ context, serviceWorker }) => {
    await postClipping(serviceWorker, { text: "from the first", url: buildWebPageUrl("first") });
    await postClipping(serviceWorker, { text: "from the second", url: buildWebPageUrl("second") });
    const panel = await openPanel(context, serviceWorker);
    const first = await openWebPage(context, buildWebPageUrl("first"));
    await expect(listedTexts(panel)).toHaveText(["from the first"]);

    await openWebPage(context, buildWebPageUrl("second"));
    await expect(listedTexts(panel)).toHaveText(["from the second"]);

    await first.bringToFront();
    await expect(listedTexts(panel)).toHaveText(["from the first"]);

    await first.close();
    await expect(listedTexts(panel)).toHaveText(["from the second"]);
  });

  test("the list follows a link, back, forward and a URL changed without reloading", async ({
    context,
    serviceWorker,
  }) => {
    for (const name of ["start", "linked", "pushed"]) {
      await postClipping(serviceWorker, { text: `from ${name}`, url: buildWebPageUrl(name) });
    }
    const panel = await openPanel(context, serviceWorker);
    const webPage = await openWebPage(context, buildWebPageUrl("start"));
    await expect(listedTexts(panel)).toHaveText(["from start"]);

    await webPage.getByRole("link", { name: "Go to linked page" }).click();
    await expect(listedTexts(panel)).toHaveText(["from linked"]);

    await webPage.goBack();
    await expect(listedTexts(panel)).toHaveText(["from start"]);

    await webPage.goForward();
    await expect(listedTexts(panel)).toHaveText(["from linked"]);

    await webPage.evaluate((url) => history.pushState(null, "", url), buildWebPageUrl("pushed"));
    await expect(listedTexts(panel)).toHaveText(["from pushed"]);
  });

  test("a panel follows only the tabs of its own window", async ({ context, serviceWorker }) => {
    for (const name of ["one", "two", "linked"]) {
      await postClipping(serviceWorker, { text: `from ${name}`, url: buildWebPageUrl(name) });
    }
    const panelOne = await openPanel(context, serviceWorker);
    const otherTab = await openWebPage(context, buildWebPageUrl("other"));
    await openWebPage(context, buildWebPageUrl("one"));
    await expect(listedTexts(panelOne)).toHaveText(["from one"]);
    const { panel: panelTwo, webPage: webPageTwo } = await openSecondWindow(
      context,
      serviceWorker,
      buildWebPageUrl("two"),
    );
    await expect(listedTexts(panelTwo)).toHaveText(["from two"]);

    // Using the first window leaves the second window's list alone.
    const sentByTwo = recordRequests(panelTwo);
    await otherTab.bringToFront();
    await expect(content(panelOne)).toHaveText(EMPTY);
    await otherTab.getByRole("link", { name: "Go to linked page" }).click();
    await expect(listedTexts(panelOne)).toHaveText(["from linked"]);
    await expect(listedTexts(panelTwo)).toHaveText(["from two"]);
    expect(sentByTwo).toEqual([]);

    // And the other way round.
    const sentByOne = recordRequests(panelOne);
    await webPageTwo.getByRole("link", { name: "Go to linked page" }).click();
    await expect(listedTexts(panelTwo)).toHaveText(["from linked"]);
    await panelTwo.bringToFront();
    await expect(content(panelTwo)).toHaveText(EMPTY);
    await expect(listedTexts(panelOne)).toHaveText(["from linked"]);
    expect(sentByOne).toEqual([]);
  });

  /**
   * Opens another browser window with a web page in front and the panel's page in a tab behind it.
   * @param {import("@playwright/test").BrowserContext} context
   * @param {import("@playwright/test").Worker} serviceWorker
   * @param {string} url of the web page
   */
  async function openSecondWindow(context, serviceWorker, url) {
    const [webPage, windowId] = await Promise.all([
      context.waitForEvent("page"),
      serviceWorker.evaluate(async (url) => (await chrome.windows.create({ url }))?.id, url),
    ]);
    await webPage.waitForURL(url);
    const [panel] = await Promise.all([
      context.waitForEvent("page"),
      serviceWorker.evaluate(async (windowId) => {
        const url = chrome.runtime.getURL("sidepanel/sidepanel.html");
        await chrome.tabs.create({ windowId, url, active: false });
      }, windowId),
    ]);
    return { panel, webPage };
  }

  test("a long text is cut until Show more, and stays expanded when only the fragment changes", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("long");
    await postClipping(serviceWorker, { text: "a".repeat(301), url: pageUrl });
    await postClipping(serviceWorker, { text: "b".repeat(300), url: pageUrl });
    const panel = await openPanel(context, serviceWorker);
    const sent = recordRequests(panel);
    const webPage = await openWebPage(context, pageUrl);
    await expect(listedTexts(panel).getByRole("paragraph")).toHaveText(["b".repeat(300), `${"a".repeat(300)}…`]);

    // Bringing the panel's tab to the front to click would change the current page, so it is clicked from inside.
    await panel.getByRole("button", { name: "Show more" }).evaluate((button) => button.click());
    await expect(listedTexts(panel)).toHaveText(["b".repeat(300), "a".repeat(301)]);
    await webPage.getByRole("link", { name: "Go to section" }).click();
    await waitUntilFollowed(panel, `${pageUrl}#section`);

    await expect(listedTexts(panel)).toHaveText(["b".repeat(300), "a".repeat(301)]);
    expect(sent).toEqual([pageUrl]);
  });

  test("a text with line breaks and a label are shown with their markup as literal text", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("markup");
    const markup = "<script>alert(1)</script>\n<img src=x onerror=alert(1)>";
    const { body } = await postClipping(serviceWorker, { text: markup, url: pageUrl });
    const label = "<script>alert(1)</script>";
    await addLabel(context, body.id, label);
    const problems = [];
    const panel = await openPanel(context, serviceWorker);
    panel.on("console", (message) => problems.push(message.text()));
    panel.on("dialog", (dialog) => {
      problems.push(dialog.message());
      return dialog.dismiss();
    });

    await openWebPage(context, pageUrl);

    await expect(listedTexts(panel)).toHaveCount(1);
    // innerText breaks lines only where the browser does, while toHaveText ignores them.
    expect(
      await listedTexts(panel)
        .getByRole("paragraph")
        .evaluate((text) => text.innerText),
    ).toBe(markup);
    await expect(listedLabels(panel)).toHaveText([label]);
    // The extension's content security policy would stop inline scripts too, so what matters is that there are none.
    await expect(content(panel).locator("script, img")).toHaveCount(0);
    expect(problems).toEqual([]);
  });

  for (const [label, answer] of [
    ["answer with clippings", undefined],
    ["logout", { status: 401, json: { error: "unauthenticated" } }],
  ]) {
    test(`a page change clears the list at once, and a late ${label} for the previous page is ignored`, async ({
      context,
      serviceWorker,
    }) => {
      await postClipping(serviceWorker, { text: "from shown", url: buildWebPageUrl("shown") });
      await postClipping(serviceWorker, { text: "from slow", url: buildWebPageUrl("slow") });
      const panel = await openPanel(context, serviceWorker);
      const shownPage = await openWebPage(context, buildWebPageUrl("shown"));
      await expect(listedTexts(panel)).toHaveText(["from shown"]);
      const slowClippings = await holdClippings(panel, buildWebPageUrl("slow"));

      await Promise.all([
        panel.waitForRequest((request) => request.url().includes("slow")),
        openWebPage(context, buildWebPageUrl("slow")),
      ]);
      await expect(content(panel)).toHaveText("");
      await shownPage.bringToFront();
      await expect(listedTexts(panel)).toHaveText(["from shown"]);
      await slowClippings.release(answer);

      await expect(content(panel)).toHaveText("from shown");
    });
  }

  /**
   * Saves `count` clippings of one page and returns them newest first.
   * @param {import("@playwright/test").Worker} serviceWorker
   * @param {string} url
   * @param {number} count
   */
  async function postClippings(serviceWorker, url, count) {
    const clippings = [];
    for (let n = 1; n <= count; n++) {
      const { body } = await postClipping(serviceWorker, { text: `clipping ${n}`, url });
      clippings.unshift(body);
    }
    return clippings;
  }

  const textsOf = (clippings) => clippings.map(({ text }) => text);
  /** The texts, each followed by the names in `labels` at the index of its clipping. */
  const textsWithLabels = (clippings, labels) => clippings.map(({ text }, index) => text + (labels[index] ?? ""));

  /** @param {import("@playwright/test").Page} panel */
  const loadMoreButton = (panel) => content(panel).getByRole("button", { name: "Load more" });

  /**
   * Clicks from inside, because bringing the panel's tab to the front would change the current page.
   * @param {import("@playwright/test").Locator} button
   */
  const clickInBackground = (button) => button.evaluate((element) => element.click());

  test("Load more shows 45 clippings 20 at a time, newest first", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("many");
    const texts = textsOf(await postClippings(serviceWorker, pageUrl, 45));
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 20));

    await clickInBackground(loadMoreButton(panel));
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 40));

    await clickInBackground(loadMoreButton(panel));
    await expect(listedTexts(panel)).toHaveText(texts);
    await expect(loadMoreButton(panel)).toBeHidden();
  });

  test("labels are listed in the Web App's order, also for clippings added by Load more", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("labelled");
    const clippings = await postClippings(serviceWorker, pageUrl, 22);
    const labelled = [
      { index: 1, id: clippings[1].id, listPage: 1 },
      { index: 21, id: clippings[21].id, listPage: 2 },
    ];
    const inWebApp = [];
    for (const clipping of labelled) {
      for (const name of ["Zebra", "αθήνα", "ideas", "Άρθρα", "écru"]) await addLabel(context, clipping.id, name);
      inWebApp.push(await savedLabels(context, clipping));
    }
    expect(inWebApp.map((names) => names.length)).toEqual([5, 5]);
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveCount(20);

    await clickInBackground(loadMoreButton(panel));

    const shown = textsWithLabels(clippings, { 1: inWebApp[0].join(""), 21: inWebApp[1].join("") });
    await expect(listedTexts(panel)).toHaveText(shown);
    for (const [n, { index }] of labelled.entries()) {
      await expect(listedLabels(listedTexts(panel).nth(index))).toHaveText(inWebApp[n]);
    }
    await expect(content(panel).getByRole("list", { name: "Labels" })).toHaveCount(2);
  });

  test("a label with 50 wide letters breaks inside the panel's width", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("wide");
    const { body } = await postClipping(serviceWorker, { text: "labelled", url: pageUrl });
    await addLabel(context, body.id, "W".repeat(50));
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedLabels(panel)).toHaveCount(1);

    for (const width of [280, 360]) {
      await panel.setViewportSize({ width, height: 600 });

      const overflows = await listedLabels(panel).evaluate((label) =>
        [document.documentElement, label].map(({ scrollWidth, clientWidth }) => scrollWidth - clientWidth),
      );
      expect(overflows).toEqual([0, 0]);
      expect((await listedLabels(panel).boundingBox()).width).toBeLessThan(width);
    }
  });

  test("a page with exactly 20 clippings has no Load more", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("twenty");
    const texts = textsOf(await postClippings(serviceWorker, pageUrl, 20));
    const panel = await openPanel(context, serviceWorker);

    await openWebPage(context, pageUrl);

    await expect(listedTexts(panel)).toHaveText(texts);
    await expect(loadMoreButton(panel)).toBeHidden();
  });

  test("Load more neither repeats nor skips when clippings change elsewhere", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("changing");
    const clippings = await postClippings(serviceWorker, pageUrl, 45);
    const texts = textsOf(clippings);
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 20));

    // One more deleted than added, so paging by count would skip one. The 20th is where the next page starts.
    await deleteClipping(context, clippings[10].id);
    await deleteClipping(context, clippings[19].id);
    await postClipping(serviceWorker, { text: "added elsewhere", url: pageUrl });

    await clickInBackground(loadMoreButton(panel));
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 40));
    await clickInBackground(loadMoreButton(panel));
    await expect(listedTexts(panel)).toHaveText(texts);
  });

  test("a late Load more answer for the previous page is ignored", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("left");
    const texts = textsOf(await postClippings(serviceWorker, pageUrl, 21));
    await postClipping(serviceWorker, { text: "from current", url: buildWebPageUrl("current") });
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 20));
    const olderClippings = await holdClippings(panel, pageUrl);

    await Promise.all([
      panel.waitForRequest((request) => request.url().includes("cursor=")),
      clickInBackground(loadMoreButton(panel)),
    ]);
    await openWebPage(context, buildWebPageUrl("current"));
    await expect(listedTexts(panel)).toHaveText(["from current"]);
    await olderClippings.release();

    await expect(content(panel)).toHaveText("from current");
  });

  test("Load more shows only Log in when the login has ended", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("ended");
    await postClippings(serviceWorker, pageUrl, 21);
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveCount(20);
    await context.clearCookies();

    await clickInBackground(loadMoreButton(panel));

    await expect(content(panel)).toHaveText("Log in");
  });

  test("expanded texts and added clippings survive Load more and a fragment-only change", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("expanded");
    const older = textsOf(await postClippings(serviceWorker, pageUrl, 20));
    const longText = "a".repeat(301);
    await postClipping(serviceWorker, { text: longText, url: pageUrl });
    const panel = await openPanel(context, serviceWorker);
    const sent = recordRequests(panel);
    const webPage = await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveCount(20);

    await clickInBackground(panel.getByRole("button", { name: "Show more" }));
    await clickInBackground(loadMoreButton(panel));
    await expect(listedTexts(panel)).toHaveText([longText, ...older]);

    await webPage.getByRole("link", { name: "Go to section" }).click();
    await waitUntilFollowed(panel, `${pageUrl}#section`);
    await expect(listedTexts(panel)).toHaveText([longText, ...older]);
    expect(sent).toEqual([pageUrl, pageUrl]);
  });

  test("a login that ended shows only Log in, and later browsing sends nothing", async ({ context, serviceWorker }) => {
    await postClipping(serviceWorker, { text: "from first", url: buildWebPageUrl("first") });
    const panel = await openPanel(context, serviceWorker);
    const webPage = await openWebPage(context, buildWebPageUrl("first"));
    await expect(listedTexts(panel)).toHaveText(["from first"]);
    await context.clearCookies();
    const sent = recordRequests(panel);

    await webPage.goto(buildWebPageUrl("second"));
    await expect(content(panel)).toHaveText("Log in");
    await webPage.goto(buildWebPageUrl("third"));
    await waitUntilFollowed(panel, buildWebPageUrl("third"));

    await expect(content(panel)).toHaveText("Log in");
    expect(sent).toEqual([buildWebPageUrl("second")]);
  });

  test("clipping the same text twice adds two clippings at the top of an open panel, without focus", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    await postClipping(serviceWorker, { text: "older", url: HOST_PAGE_URL });
    const panel = await openPanel(context, serviceWorker);
    await openSelection(context, "clipped");
    await expect(listedTexts(panel)).toHaveText(["older"]);

    await clip(extensionPage, { selectionText: "clipped" });
    await expect(listedTexts(panel)).toHaveText(["clipped", "older"]);

    await clip(extensionPage, { selectionText: "clipped" });
    await expect(listedTexts(panel)).toHaveText(["clipped", "clipped", "older"]);
  });

  test("a saved clip brings every panel on the page back to its newest 20, whatever the fragment", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    const texts = textsOf(await postClippings(serviceWorker, HOST_PAGE_URL, 25));
    const panelOne = await openPanel(context, serviceWorker);
    await openSelection(context, "clipped");
    const { panel: panelTwo } = await openSecondWindow(context, serviceWorker, `${HOST_PAGE_URL}#section`);
    for (const panel of [panelOne, panelTwo]) {
      await expect(listedTexts(panel)).toHaveText(texts.slice(0, 20));
      await clickInBackground(loadMoreButton(panel));
      await expect(listedTexts(panel)).toHaveText(texts);
    }

    await clip(extensionPage, { selectionText: "clipped" });

    for (const panel of [panelOne, panelTwo]) {
      await expect(listedTexts(panel)).toHaveText(["clipped", ...texts.slice(0, 19)]);
      await expect(loadMoreButton(panel)).toBeVisible();
    }
  });

  /**
   * Saves 21 clippings of one page, so one is older than the newest 20. The newest text is cut until "Show more".
   * @param {import("@playwright/test").Worker} serviceWorker
   * @param {string} url
   */
  async function postLongAndOlder(serviceWorker, url) {
    const older = await postClippings(serviceWorker, url, 20);
    const { body } = await postClipping(serviceWorker, { text: "a".repeat(301), url });
    return [body, ...older];
  }

  /**
   * Expands the long text and adds the older clipping, so the list shows all of `texts` in full.
   * @param {import("@playwright/test").Page} panel
   * @param {string[]} texts
   */
  async function expandList(panel, texts) {
    await expect(listedTexts(panel)).toHaveCount(20);
    await clickInBackground(panel.getByRole("button", { name: "Show more" }));
    await clickInBackground(loadMoreButton(panel));
    await expect(listedTexts(panel)).toHaveText(texts);
  }

  test("a rejected clip is reported above the list, which stays as the user left it", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    const texts = textsOf(await postLongAndOlder(serviceWorker, HOST_PAGE_URL));
    const panel = await openPanel(context, serviceWorker);
    await openSelection(context, "clipped");
    await expandList(panel, texts);
    const sent = recordRequests(panel);

    await context.route(API_URL, (route) => route.abort("connectionrefused"));
    await clip(extensionPage, { selectionText: "clipped" });

    const failure = panel.getByRole("alert");
    await expect(failure).toHaveText(`${LAST_CLIP_NOT_SAVED}${UNREACHABLE}`);
    await expect(listedTexts(panel)).toHaveText(texts);
    expect((await failure.boundingBox()).y).toBeLessThan((await content(panel).boundingBox()).y);
    expect(sent).toEqual([]);
  });

  /**
   * Does `act`, which makes the panel ask for its clippings, and waits until it has had time to react to the answer.
   * @param {import("@playwright/test").Page} panel
   * @param {() => Promise<unknown>} act
   */
  async function waitUntilRefreshed(panel, act) {
    const [request] = await Promise.all([panel.waitForRequest((request) => request.url().startsWith(API_URL)), act()]);
    await (await request.response())?.finished();
    await panel.evaluate(() => new Promise((resolve) => setTimeout(resolve)));
  }

  test("on focus the panel shows a clipping added elsewhere and drops one deleted elsewhere", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("edited");
    const clippings = await postClippings(serviceWorker, pageUrl, 22);
    const texts = textsOf(clippings);
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 20));

    await deleteClipping(context, clippings[5].id);
    await expect(listedTexts(panel)).toHaveText(texts.slice(0, 20));
    await returnToPanel(panel);
    await expect(listedTexts(panel)).toHaveText([...texts.slice(0, 5), ...texts.slice(6, 21)]);

    await postClipping(serviceWorker, { text: "added elsewhere", url: pageUrl });
    await expect(listedTexts(panel).first()).toHaveText(texts[0]);
    await returnToPanel(panel);
    await expect(listedTexts(panel)).toHaveText(["added elsewhere", ...texts.slice(0, 5), ...texts.slice(6, 20)]);
  });

  test("on focus the panel keeps an unchanged list as the user left it, also when the refresh fails", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("unchanged");
    const clippings = await postLongAndOlder(serviceWorker, pageUrl);
    await addLabel(context, clippings[0].id, "Ruby");
    await addLabel(context, clippings[20].id, "Work");
    const texts = textsWithLabels(clippings, { 0: "Ruby", 20: "Work" });
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    await expandList(panel, texts);

    await waitUntilRefreshed(panel, () => returnToPanel(panel));
    await expect(content(panel)).toHaveText(texts.join(""));

    for (const respond of [
      (route) => route.abort("connectionrefused"),
      (route) => route.fulfill({ status: 403, json: { error: "forbidden_origin" } }),
      (route) => route.fulfill({ status: 500, body: "{}" }),
    ]) {
      await panel.route(`${API_URL}?*`, respond);
      await waitUntilRefreshed(panel, () => returnToPanel(panel));
      await expect(content(panel)).toHaveText(texts.join(""));
      await panel.unroute(`${API_URL}?*`);
    }
  });

  test("on focus the panel shows labels added, removed and deleted in the Web App", async ({
    context,
    serviceWorker,
  }) => {
    const pageUrl = buildWebPageUrl("relabelled");
    const clippings = await postLongAndOlder(serviceWorker, pageUrl);
    const [, first, second] = clippings;
    for (const [{ id }, name] of [
      [first, "Ideas"],
      [first, "Work"],
      [second, "Work"],
      [second, "Zebra"],
    ]) {
      await addLabel(context, id, name);
    }
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);

    let shown = textsWithLabels(clippings, { 1: "IdeasWork", 2: "WorkZebra" });
    for (const { change, labels } of [
      { change: () => addLabel(context, first.id, "Ruby"), labels: { 1: "IdeasRubyWork", 2: "WorkZebra" } },
      { change: () => removeLabel(context, first.id, "Ideas"), labels: { 1: "RubyWork", 2: "WorkZebra" } },
      { change: () => deleteLabel(context, "Work"), labels: { 1: "Ruby", 2: "Zebra" } },
    ]) {
      await expandList(panel, shown);
      await change();
      await expect(listedTexts(panel)).toHaveText(shown);

      await returnToPanel(panel);

      shown = textsWithLabels(clippings, labels);
      await expect(listedTexts(panel)).toHaveText([`${"a".repeat(300)}…Show more`, ...shown.slice(1, 20)]);
      await expect(loadMoreButton(panel)).toBeVisible();
    }
  });

  test("Show more clicked together with the focus leaves the text expanded", async ({ context, serviceWorker }) => {
    const pageUrl = buildWebPageUrl("clicked");
    const longText = "a".repeat(301);
    const { body } = await postClipping(serviceWorker, { text: longText, url: pageUrl });
    await addLabel(context, body.id, "Ruby");
    const panel = await openPanel(context, serviceWorker);
    await openWebPage(context, pageUrl);
    const showMore = panel.getByRole("button", { name: "Show more" });
    await expect(showMore).toBeVisible();

    await waitUntilRefreshed(panel, () =>
      showMore.evaluate((button) => {
        window.dispatchEvent(new Event("focus"));
        button.click();
      }),
    );

    await expect(content(panel)).toHaveText(`${longText}Ruby`);
  });

  test("on focus the panel shows Log in after a logout, and the current page's clippings after a login", async ({
    context,
    serviceWorker,
  }) => {
    await postClipping(serviceWorker, { text: "from first", url: buildWebPageUrl("first") });
    const panel = await openPanel(context, serviceWorker);
    const webPage = await openWebPage(context, buildWebPageUrl("first"));
    await expect(listedTexts(panel)).toHaveText(["from first"]);

    await context.clearCookies();
    await expect(listedTexts(panel)).toHaveText(["from first"]);
    await returnToPanel(panel);
    await expect(content(panel)).toHaveText("Log in");

    await webPage.goto(buildWebPageUrl("second"));
    await logIn(context);
    await postClipping(serviceWorker, { text: "from second", url: buildWebPageUrl("second") });
    await webPage.bringToFront();
    await waitUntilFollowed(panel, buildWebPageUrl("second"));
    await expect(content(panel)).toHaveText("Log in");
    await returnToPanel(panel);
    await expect(listedTexts(panel)).toHaveText(["from second"]);
  });

  test("a saved clip replaces Log in with the list, without focus", async ({
    context,
    serviceWorker,
    extensionPage,
  }) => {
    await context.clearCookies();
    const panel = await openPanel(context, serviceWorker);
    const hostPage = await openSelection(context, "clipped");
    await logIn(context);
    await postClipping(serviceWorker, { text: "older", url: HOST_PAGE_URL });
    await hostPage.bringToFront();
    await waitUntilFollowed(panel, HOST_PAGE_URL);
    await expect(content(panel)).toHaveText("Log in");

    await clip(extensionPage, { selectionText: "clipped" });

    await expect(listedTexts(panel)).toHaveText(["clipped", "older"]);
  });

  test("a refused request for clippings shows only could not be reached", async ({ context, serviceWorker }) => {
    const panel = await openPanel(context, serviceWorker);
    await panel.route(`${API_URL}?*`, (route) => route.abort("connectionrefused"));

    await openWebPage(context, buildWebPageUrl("refused"));

    await expect(content(panel)).toHaveText(UNREACHABLE);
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

  test("the panel asks for the current page again after a saved clip, but sends nothing for a rejected one", async ({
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
    const pageRequest = `GET ${API_URL}?url=${encodeURIComponent(HOST_PAGE_URL)}`;
    expect(panelRequests()).toEqual([`GET ${SESSION_URL}`, `GET ${SESSION_URL}`, pageRequest]);

    await context.unroute(API_URL);
    await clip(extensionPage, { selectionText: "Some text" });
    await expect(listedTexts(panel)).toHaveText(["Some text"]);
    expect(panelRequests()).toEqual([`GET ${SESSION_URL}`, `GET ${SESSION_URL}`, pageRequest, pageRequest]);
  });
});
