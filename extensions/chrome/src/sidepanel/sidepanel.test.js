// @vitest-environment jsdom
// Runs the side panel's entry point on its own page, with a stubbed browser and web app.
import fs from "node:fs";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { BASE_URL } from "../config.js";

const PANEL_HTML = fs.readFileSync("src/sidepanel/sidepanel.html", "utf8");
const X = "https://example.com/x";
const Y = "https://example.com/y";
const Z = "https://example.com/z";
const SETTINGS = "chrome://settings/";

const EMPTY = "No clippings for this page yet.";
const UNREACHABLE = "Clippy could not be reached.";
const LOG_IN = "Log in";
const NOTHING = "";
const UNREACHABLE_ANSWERS = [undefined, 400, 403, 500];

const captureListener = (listeners, name) => ({ addListener: (listener) => (listeners[name] = listener) });

/** Waits until the panel has handled everything that already happened. */
const settle = () => new Promise((resolve) => setTimeout(resolve));

/** The name of a request for the clippings of the page at `url` that are older than those listed so far. */
const olderThan = (cursor, url) => `${url} older than ${cursor}`;

/** Sent requests, named "session" or after the page URL whose clippings are asked for. The test answers each one. */
function buildWebAppStub() {
  const requests = [];
  let lastId = 0;
  async function respond(n, status, { texts, nextCursor = null }) {
    const { resolve, reject } = requests[n - 1];
    const clippings = texts.map((text) => ({ id: ++lastId, text, labels: [] }));
    const body = status === 204 ? null : JSON.stringify({ clippings, next_cursor: nextCursor });
    if (status) resolve(new Response(body, { status }));
    else reject(new TypeError("Failed to fetch"));
    await settle();
  }
  return {
    fetch: (input) =>
      new Promise((resolve, reject) => {
        const { pathname, searchParams } = new URL(input);
        const page = pathname === "/api/v1/session" ? "session" : searchParams.get("url");
        const cursor = searchParams.get("cursor");
        requests.push({ name: cursor === null ? page : olderThan(cursor, page), resolve, reject });
      }),
    sent: () => requests.map((request) => request.name),
    /** Answers the nth request with a status and texts, or refuses the connection when there is no status. */
    answer: (n, status, ...texts) => respond(n, status, { texts }),
    /** Answers the nth request with texts and a cursor for the older clippings that still exist. */
    answerBefore: (n, nextCursor, ...texts) => respond(n, 200, { texts, nextCursor }),
  };
}

/** A window with one active tab. The test answers the tab reads itself while they are held. */
function buildBrowserStub(url, { holdTabReads: startHeld = false, lastClip = undefined } = {}) {
  const listeners = {};
  const heldReads = [];
  let activeTab = url === null ? undefined : { id: 1, url };
  let holdReads = startHeld;
  async function recordLastClip(newValue) {
    listeners.stored({ lastClip: { newValue } });
    await settle();
  }
  return {
    chrome: {
      tabs: {
        query: async () => {
          const tabs = activeTab ? [activeTab] : [];
          if (holdReads) await new Promise((resolve) => heldReads.push(resolve));
          return tabs;
        },
        create: vi.fn(),
        onActivated: captureListener(listeners, "activated"),
        onUpdated: captureListener(listeners, "updated"),
      },
      action: { setBadgeText: vi.fn().mockResolvedValue(undefined) },
      storage: { session: { get: async () => ({ lastClip }), onChanged: captureListener(listeners, "stored") } },
    },
    async switchTo(url) {
      activeTab = { id: 2, url };
      listeners.activated({ tabId: 2, windowId: 1 });
      await settle();
    },
    async navigateTo(url) {
      activeTab = { ...activeTab, url };
      listeners.updated(activeTab.id, { url }, activeTab);
      await settle();
    },
    async updateTab(changes, tab = activeTab) {
      listeners.updated(tab.id, changes, tab);
      await settle();
    },
    saveClip: (url) => recordLastClip({ id: "1", saved: true, url }),
    failClip: (reason) => recordLastClip({ id: "2", saved: false, reason }),
    holdTabReads: () => (holdReads = true),
    async answerTabRead(n) {
      heldReads[n - 1]();
      await settle();
    },
  };
}

async function openPanel(url, options) {
  const browser = buildBrowserStub(url, options);
  const webApp = buildWebAppStub();
  vi.stubGlobal("chrome", browser.chrome);
  vi.stubGlobal("fetch", webApp.fetch);
  document.body.replaceWith(new DOMParser().parseFromString(PANEL_HTML, "text/html").body);
  await import("./sidepanel.js");
  await settle();
  return { ...browser, ...webApp };
}

async function openLoggedIn(url, ...texts) {
  const panel = await openPanel(url);
  await panel.answer(1, 204);
  if (url.startsWith("http")) await panel.answer(2, 200, ...texts);
  return panel;
}

async function openLoggedOut(url) {
  const panel = await openPanel(url);
  await panel.answer(1, 401);
  return panel;
}

async function focusPanel() {
  window.dispatchEvent(new Event("focus"));
  await settle();
}

const shown = () => document.querySelector("main").textContent;
const shownFailure = () => document.querySelector("[role=alert]").textContent;

beforeEach(() => {
  vi.resetModules();
  vi.spyOn(window, "addEventListener");
});

afterEach(() => {
  // Every opened panel listens on the same window, so the earlier ones must stop.
  for (const [name, listener] of window.addEventListener.mock.calls) window.removeEventListener(name, listener);
  vi.restoreAllMocks();
  vi.unstubAllGlobals();
});

describe("opening the panel", () => {
  test("shows nothing until the login is known, then only Log in, without sending the page", async () => {
    const panel = await openPanel(X);
    expect(shown()).toBe(NOTHING);

    await panel.answer(1, 401);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toEqual(["session"]);
  });

  test("closes when the close button is clicked", async () => {
    await openPanel(X);
    vi.spyOn(window, "close").mockImplementation(() => {});

    document.querySelector("#close").click();

    expect(window.close).toHaveBeenCalled();
  });

  test("asks for the page's clippings once the user is known to be logged in", async () => {
    const panel = await openPanel(X);
    expect(panel.sent()).toEqual(["session"]);

    await panel.answer(1, 204);
    expect(shown()).toBe(NOTHING);
    await panel.answer(2, 200, "first", "second");

    expect(shown()).toBe("firstsecond");
    expect(panel.sent()).toEqual(["session", X]);
  });

  test.each([
    SETTINGS,
    "file:///tmp/a.html",
    "about:blank",
    "chrome-extension://abc/page.html",
    `view-source:${X}`,
    `blob:${X}`,
    undefined,
    null,
  ])("shows the empty message for a tab at %s without asking for clippings", async (url) => {
    const panel = await openPanel(url);
    expect(shown()).toBe(NOTHING);

    await panel.answer(1, 204);

    expect(shown()).toBe(EMPTY);
    expect(panel.sent()).toEqual(["session"]);
  });

  test.each([undefined, 403, 500])("says that Clippy could not be reached for a check answered %s", async (status) => {
    const panel = await openPanel(X);

    await panel.answer(1, status);

    expect(shown()).toBe(UNREACHABLE);
    expect(panel.sent()).toEqual(["session"]);
  });

  test("uses the page that is current when the login is confirmed", async () => {
    const panel = await openPanel(X);

    await panel.switchTo(Y);
    await panel.answer(1, 204);

    expect(panel.sent()).toEqual(["session", Y]);
  });

  test("sends no page when the user moved to a page that cannot be clipped before the login is confirmed", async () => {
    const panel = await openPanel(X);

    await panel.switchTo(SETTINGS);
    await panel.answer(1, 204);

    expect(shown()).toBe(EMPTY);
    expect(panel.sent()).toEqual(["session"]);
  });

  test("sends nothing on focus until the first page is read", async () => {
    const panel = await openPanel(X, { holdTabReads: true });

    await focusPanel();
    expect(panel.sent()).toEqual([]);

    // The first read is the panel's own, the second clears the badge.
    await panel.answerTabRead(1);
    expect(panel.sent()).toEqual(["session"]);
  });

  test("sends no page visited before the user turns out to be logged out", async () => {
    const panel = await openPanel(X);

    await panel.switchTo(Y);
    await panel.navigateTo(Z);
    await panel.answer(1, 401);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toEqual(["session"]);
  });
});

describe("following the current page", () => {
  test.each(["switchTo", "navigateTo"])("clears the list at once and shows the new page's on %s", async (move) => {
    const panel = await openLoggedIn(X, "from x");

    await panel[move](Y);
    expect(shown()).toBe(NOTHING);
    await panel.answer(3, 200, "from y");

    expect(shown()).toBe("from y");
    expect(panel.sent()).toEqual(["session", X, Y]);
  });

  test.each([
    ["https://example.com/a?id=1#x", "https://example.com/a?id=1"],
    ["https://example.com/a#", "https://example.com/a"],
    ["https://example.com/#/route?q=1#z", "https://example.com/"],
  ])("asks for %s without its fragment", async (url, page) => {
    const panel = await openLoggedIn(url, "text");

    expect(panel.sent()).toEqual(["session", page]);
  });

  test("leaves an expanded text alone when only the fragment changes or nothing does", async () => {
    const longText = "a".repeat(301);
    const panel = await openLoggedIn(X, longText);
    document.querySelector("main button").click();

    await panel.navigateTo(`${X}#one`);
    await panel.navigateTo(`${X}#two`);
    await panel.navigateTo(X);
    await panel.updateTab({ status: "loading" });
    await panel.updateTab({ title: "New title" });
    await panel.switchTo(X);

    expect(shown()).toBe(longText);
    expect(panel.sent()).toEqual(["session", X]);
  });

  test.each(["https://e.com/a?id=2", "https://e.com/a", "https://e.com/a/?id=1", "http://e.com/a?id=1"])(
    "treats %s as another page than https://e.com/a?id=1",
    async (url) => {
      const panel = await openLoggedIn("https://e.com/a?id=1", "text");

      await panel.navigateTo(url);

      expect(panel.sent().at(-1)).toBe(url);
      expect(shown()).toBe(NOTHING);
    },
  );

  test("ignores a tab in the background", async () => {
    const panel = await openLoggedIn(X, "from x");

    await panel.updateTab({ url: Y }, { id: 9, url: Y });

    expect(shown()).toBe("from x");
    expect(panel.sent()).toEqual(["session", X]);
  });

  test("shows the empty message on a page that cannot be clipped without a request, and lists on return", async () => {
    const panel = await openLoggedIn(X, "from x");

    await panel.switchTo(SETTINGS);
    expect(shown()).toBe(EMPTY);
    expect(panel.sent()).toEqual(["session", X]);

    await panel.switchTo(X);
    await panel.answer(3, 200, "from x again");
    expect(shown()).toBe("from x again");
  });

  test.each(UNREACHABLE_ANSWERS)(
    "says that Clippy could not be reached for a page answered %s, and still follows",
    async (status) => {
      const panel = await openLoggedIn(X, "from x");

      await panel.switchTo(Y);
      await panel.answer(3, status);
      expect(shown()).toBe(UNREACHABLE);

      await panel.switchTo(Z);
      await panel.answer(4, 200, "from z");
      expect(shown()).toBe("from z");
      expect(panel.sent()).toEqual(["session", X, Y, Z]);
    },
  );
});

describe("a saved clip", () => {
  test.each([
    ["the list", ["older"]],
    ["the empty message", []],
  ])("from the current page updates %s without focus, whatever the fragments", async (_label, texts) => {
    const panel = await openLoggedIn(`${X}#one`, ...texts);

    await panel.saveClip(`${X}#two`);
    await panel.answer(3, 200, "clip", ...texts);

    expect(shown()).toBe(["clip", ...texts].join(""));
    expect(panel.sent()).toEqual(["session", X, X]);
  });

  test("from another page only hides an earlier failure", async () => {
    const longText = "a".repeat(301);
    const panel = await openLoggedIn("https://e.com/a?id=1", longText);
    document.querySelector("main button").click();

    for (const url of ["https://e.com/a?id=2", "https://e.com/b?id=1", "http://e.com/a?id=1"]) {
      await panel.failClip("blank");
      expect(shownFailure()).not.toBe("");
      await panel.saveClip(url);
      expect(shownFailure()).toBe("");
    }

    expect(shown()).toBe(longText);
    expect(panel.sent()).toEqual(["session", "https://e.com/a?id=1"]);
  });

  test.each([
    ["the empty message", openLoggedIn, EMPTY],
    ["Log in", openLoggedOut, LOG_IN],
  ])("without a page URL leaves %s of a page that cannot be clipped", async (_label, open, expected) => {
    const panel = await open(SETTINGS);

    await panel.saveClip(undefined);

    expect(shown()).toBe(expected);
    expect(panel.sent()).toEqual(["session"]);
  });

  test.each([
    ["logged in", 204, NOTHING, ["session", X]],
    ["logged out", 401, LOG_IN, ["session"]],
  ])("from before the panel opened changes nothing for a user who is %s", async (...row) => {
    const [, status, expected, sent] = row;
    const panel = await openPanel(X, { lastClip: { id: "0", saved: true, url: X } });

    await panel.answer(1, status);

    expect(shown()).toBe(expected);
    expect(panel.sent()).toEqual(sent);
  });

  test("before the first page is read sends nothing, and is listed once the login is known", async () => {
    const panel = await openPanel(X, { holdTabReads: true });

    await panel.saveClip(X);
    expect(panel.sent()).toEqual([]);

    await panel.answerTabRead(1);
    expect(panel.sent()).toEqual(["session"]);
    await panel.answer(1, 204);
    await panel.answer(2, 200, "clip");
    expect(shown()).toBe("clip");
  });

  test("from a page the user has left is listed only when they go back", async () => {
    const panel = await openLoggedIn(X);
    await panel.switchTo(Y);
    await panel.answer(3, 200, "from y");

    await panel.saveClip(X);
    expect(shown()).toBe("from y");
    expect(panel.sent()).toEqual(["session", X, Y]);

    await panel.switchTo(X);
    await panel.answer(4, 200, "clip");
    expect(shown()).toBe("clip");
  });

  test.each([
    ["clippings", 200, ["clip"]],
    ["a logout", 401, []],
  ])("ignores %s answered after the user left the page", async (_label, status, texts) => {
    const panel = await openLoggedIn(X, "from x");
    await panel.saveClip(X);
    await panel.switchTo(Y);
    await panel.answer(4, 200, "from y");

    await panel.answer(3, status, ...texts);

    expect(shown()).toBe("from y");
  });
});

describe("a saved clip while the clippings are not shown", () => {
  test.each([
    ["Log in is shown", 401],
    ["the login check failed", 500],
    ["the login is still being checked", undefined],
  ])("from the current page proves the login when %s", async (_label, status) => {
    const panel = await openPanel(X);
    if (status) await panel.answer(1, status);

    await panel.saveClip(X);
    await panel.answer(2, 200, "clip");
    expect(shown()).toBe("clip");

    await panel.switchTo(Y);
    await panel.answer(3, 200, "from y");
    expect(shown()).toBe("from y");
    expect(panel.sent()).toEqual(["session", X, Y]);
  });

  test("from another page leaves Log in", async () => {
    const panel = await openLoggedOut(X);

    await panel.saveClip(Y);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toEqual(["session"]);
  });

  test.each([401, 500])("wins over an earlier login check answered later with %i", async (status) => {
    const panel = await openLoggedOut(X);
    await focusPanel();

    await panel.saveClip(X);
    await panel.answer(2, status);
    await panel.answer(3, 200, "clip");

    expect(shown()).toBe("clip");
  });

  test("shows Log in again when the login has ended meanwhile", async () => {
    const panel = await openLoggedOut(X);

    await panel.saveClip(X);
    await panel.answer(2, 401);

    expect(shown()).toBe(LOG_IN);
  });
});

test.each([
  ["blank", "There is no text to clip."],
  ["unauthenticated", "You are not logged in to Clippy."],
])("a clip rejected as %s says why, leaves the list alone and sends nothing", async (reason, message) => {
  const longText = "a".repeat(301);
  const panel = await openLoggedIn(X, longText);
  document.querySelector("main button").click();

  await panel.failClip(reason);

  expect(shownFailure()).toContain(message);
  expect(shown()).toBe(longText);
  expect(panel.sent()).toEqual(["session", X]);
});

describe("overlapping refreshes", () => {
  test("a focus refresh that fails does not discard a saved clip's pending reload", async () => {
    const panel = await openLoggedIn(X, "older");
    await panel.saveClip(X);
    await focusPanel();

    await panel.answer(4, 500);
    expect(shown()).toBe("older");
    await panel.answer(3, 200, "clip", "older");

    expect(shown()).toBe("clipolder");
  });

  test("an answer from before the last clip does not remove it", async () => {
    const panel = await openLoggedIn(X, "older");
    await focusPanel();
    await panel.saveClip(X);
    await panel.saveClip(X);

    await panel.answer(5, 200, "second clip", "first clip", "older");
    await panel.answer(4, 200, "first clip", "older");
    await panel.answer(3, 200, "older");

    expect(shown()).toBe("second clipfirst clipolder");
  });

  const loadMore = () => document.querySelector("main button").click();
  test.each([
    { sent: "Load more first", acts: [loadMore, focusPanel], answers: [3, 4] },
    { sent: "Load more first", acts: [loadMore, focusPanel], answers: [4, 3] },
    { sent: "the refresh first", acts: [focusPanel, loadMore], answers: [3, 4] },
    { sent: "the refresh first", acts: [focusPanel, loadMore], answers: [4, 3] },
  ])("a logout found by both $sent, answered as $answers, leaves only Log in", async ({ acts, answers }) => {
    const panel = await openPanel(X);
    await panel.answer(1, 204);
    await panel.answerBefore(2, "cursor", "from x");

    for (const act of acts) await act();
    for (const request of answers) await panel.answer(request, 401);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toHaveLength(4);
  });
});

describe("late answers", () => {
  test.each([
    ["clippings", 200, ["from x"]],
    ["no clippings", 200, []],
    ["a failure", 500, []],
    ["a logout", 401, []],
  ])("ignores %s for a previous page", async (_label, status, texts) => {
    const panel = await openPanel(X);
    await panel.answer(1, 204);
    await panel.switchTo(Y);

    await panel.answer(2, status, ...texts);
    expect(shown()).toBe(NOTHING);

    await panel.answer(3, 200, "from y");
    expect(shown()).toBe("from y");
    await panel.switchTo(Z);
    expect(panel.sent()).toEqual(["session", X, Y, Z]);
  });

  test("keeps the empty message of a page that cannot be clipped", async () => {
    const panel = await openPanel(X);
    await panel.answer(1, 204);
    await panel.switchTo(SETTINGS);

    await panel.answer(2, 401);

    expect(shown()).toBe(EMPTY);
  });

  test("shows the last answer for a page the user left and came back to", async () => {
    const panel = await openPanel(X);
    await panel.answer(1, 204);
    await panel.switchTo(Y);
    await panel.switchTo(X);

    await panel.answer(4, 200, "from x, second");
    await panel.answer(3, 200, "from y");
    await panel.answer(2, 200, "from x, first");

    expect(shown()).toBe("from x, second");
  });

  test("ends on the later page when tab reads are answered out of order", async () => {
    const panel = await openLoggedIn(X, "from x");
    panel.holdTabReads();
    await panel.switchTo(Y);
    await panel.switchTo(Z);

    await panel.answerTabRead(2);
    await panel.answerTabRead(1);

    expect(panel.sent()).toEqual(["session", X, Z]);
  });
});

describe("loading older clippings", () => {
  /** A listed page whose "Load more" was clicked, which is request 3. */
  async function openLoadingMore() {
    const panel = await openPanel(X);
    await panel.answer(1, 204);
    await panel.answerBefore(2, "cursor", "newer x");
    document.querySelector("main button").click();
    return panel;
  }

  const lateAnswers = [
    ["clippings", 200, ["older x"]],
    ["a failure", 500, []],
    ["a logout", 401, []],
  ];

  test("leaves only Log in when the user turns out to be logged out", async () => {
    const panel = await openLoadingMore();

    await panel.answer(3, 401);
    expect(shown()).toBe(LOG_IN);

    await panel.switchTo(Y);
    await focusPanel();
    expect(panel.sent()).toEqual(["session", X, olderThan("cursor", X), "session"]);
  });

  test.each(lateAnswers)("ignores %s for a previous page, before its own arrive", async (_label, status, texts) => {
    const panel = await openLoadingMore();
    await panel.switchTo(Y);

    await panel.answer(3, status, ...texts);
    expect(shown()).toBe(NOTHING);

    await panel.answer(4, 200, "from y");
    expect(shown()).toBe("from y");
  });

  test.each(lateAnswers)("ignores %s for a previous page, after its own arrived", async (_label, status, texts) => {
    const panel = await openLoadingMore();
    await panel.switchTo(Y);
    await panel.answer(4, 200, "from y");

    await panel.answer(3, status, ...texts);

    expect(shown()).toBe("from y");
  });

  test("ignores clippings asked for in an earlier visit to the same page", async () => {
    const panel = await openLoadingMore();
    await panel.switchTo(Y);
    await panel.switchTo(X);
    await panel.answer(5, 200, "newest x");

    await panel.answer(3, 200, "older x");

    expect(shown()).toBe("newest x");
  });

  test("adds them when only the fragment changed meanwhile, which is never sent", async () => {
    const panel = await openPanel(`${X}#intro`);
    await panel.answer(1, 204);
    await panel.answerBefore(2, "cursor", "newer x");
    document.querySelector("main button").click();

    await panel.navigateTo(`${X}#one`);
    await panel.answer(3, 200, "older x");

    expect(shown()).toBe("newer xolder x");
    expect(panel.sent()).toEqual(["session", X, olderThan("cursor", X)]);
  });
});

describe("logged out", () => {
  test("replaces the list with Log in when the user turns out to be logged out", async () => {
    const panel = await openLoggedIn(X, "from x");

    await panel.switchTo(Y);
    await panel.answer(3, 401);

    expect(shown()).toBe(LOG_IN);
  });

  test("sends nothing while Log in is shown", async () => {
    const panel = await openLoggedOut(X);

    await panel.switchTo(Y);
    await panel.navigateTo(Z);
    await panel.navigateTo(`${Z}#fragment`);
    await panel.switchTo(SETTINGS);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toEqual(["session"]);
  });

  test("keeps Log in when an earlier request is answered later", async () => {
    const panel = await openPanel(X);
    await panel.answer(1, 204);
    await focusPanel();
    await panel.answer(3, 401);

    await panel.answer(2, 200, "from x");

    expect(shown()).toBe(LOG_IN);
  });
});

describe("returning to the panel", () => {
  test("lists the page that is current now after logging in elsewhere", async () => {
    const panel = await openLoggedOut(X);
    await panel.switchTo(Y);

    await focusPanel();
    await panel.answer(2, 204);
    await panel.answer(3, 200, "from y");

    expect(shown()).toBe("from y");
    expect(panel.sent()).toEqual(["session", "session", Y]);
  });

  test("checks the login again after a list gave way to Log in", async () => {
    const panel = await openLoggedIn(X, "from x");
    await focusPanel();
    await panel.answer(3, 401);

    await focusPanel();
    expect(panel.sent()).toEqual(["session", X, X, "session"]);
    await panel.answer(4, 204);
    await panel.answer(5, 200, "from x again");

    expect(shown()).toBe("from x again");
    expect(panel.sent()).toEqual(["session", X, X, "session", X]);
  });

  test("keeps Log in when the user is still logged out", async () => {
    const panel = await openLoggedOut(X);

    await focusPanel();
    await panel.answer(2, 401);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toEqual(["session", "session"]);
  });

  test.each([
    [200, "new"],
    [401, LOG_IN],
    [500, "from x"],
  ])("asks only for the listed page's clippings, answered %i", async (status, expected) => {
    const panel = await openLoggedIn(X, "from x");

    await focusPanel();
    expect(shown()).toBe("from x");
    await panel.answer(3, status, "new");

    expect(shown()).toBe(expected);
    expect(panel.sent()).toEqual(["session", X, X]);
  });

  test.each([
    [204, EMPTY],
    [401, LOG_IN],
    [500, UNREACHABLE],
  ])("checks only the login on a page that cannot be clipped, answered %i", async (status, expected) => {
    const panel = await openLoggedIn(SETTINGS);

    await focusPanel();
    expect(shown()).toBe(EMPTY);
    await panel.answer(2, status);

    expect(shown()).toBe(expected);
    expect(panel.sent()).toEqual(["session", "session"]);
  });

  test.each([
    ["the panel gets focus", focusPanel, X],
    ["the user moves to another page", (panel) => panel.switchTo(Y), Y],
  ])("checks the login again after a failed check when %s", async (_label, act, page) => {
    const panel = await openPanel(X);
    await panel.answer(1, 500);

    await act(panel);
    expect(panel.sent()).toEqual(["session", "session"]);
    await panel.answer(2, 204);
    await panel.answer(3, 200, "text");

    expect(shown()).toBe("text");
    expect(panel.sent()).toEqual(["session", "session", page]);
  });

  test.each([
    ["logged in on a page that cannot be clipped", () => openLoggedIn(SETTINGS)],
    ["logged out", () => openLoggedOut(X)],
  ])("forgets the login of a user who was %s when a check on focus fails", async (_label, open) => {
    const panel = await open();
    await focusPanel();
    await panel.answer(2, 500);

    await panel.switchTo(Y);
    expect(panel.sent()).toEqual(["session", "session", "session"]);
    await panel.answer(3, 500);
    await focusPanel();

    expect(shown()).toBe(UNREACHABLE);
    expect(panel.sent()).toEqual(["session", "session", "session", "session"]);
  });

  test("checks the login again after a failed check when moving to a page that cannot be clipped", async () => {
    const panel = await openPanel(X);
    await panel.answer(1, 500);

    await panel.switchTo(SETTINGS);
    await panel.answer(2, 204);

    expect(shown()).toBe(EMPTY);
    expect(panel.sent()).toEqual(["session", "session"]);
  });
});

describe("overlapping login checks", () => {
  test.each([
    [204, 401, NOTHING, ["session", "session", "session", X]],
    [401, 204, LOG_IN, ["session", "session", "session"]],
    [204, 204, NOTHING, ["session", "session", "session", X]],
  ])("a check answered %i wins over an earlier one answered later with %i", async (...row) => {
    const [later, earlier, expected, sent] = row;
    const panel = await openLoggedOut(X);
    await focusPanel();
    await focusPanel();

    await panel.answer(3, later);
    await panel.answer(2, earlier);

    expect(shown()).toBe(expected);
    expect(panel.sent()).toEqual(sent);
  });

  test("a check from a page the user left does not undo a later logout", async () => {
    const panel = await openLoggedIn(SETTINGS);
    await focusPanel();
    await panel.switchTo(X);
    await panel.answer(3, 401);

    await panel.answer(2, 204);

    expect(shown()).toBe(LOG_IN);
    expect(panel.sent()).toEqual(["session", "session", X]);
  });
});

test("Log in opens the login page in a new tab", async () => {
  const panel = await openLoggedOut(X);

  document.querySelector("main button").click();

  expect(panel.chrome.tabs.create).toHaveBeenCalledExactlyOnceWith({ url: `${BASE_URL}/users/sign_in` });
});
