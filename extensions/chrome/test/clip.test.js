import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { BADGE_CLEAR_DELAY_MS, BASE_URL } from "../config.js";
import { clipSelection } from "../lib/clip.js";
import { LAST_CLIP_FAILURE_KEY } from "../lib/last-failure.js";
import { CLIP_MENU_ITEM_ID } from "../lib/menu.js";

const TAB = { id: 7, url: "https://example.com/article", title: "An article" };

function buildClickInfo(overrides = {}) {
  return { menuItemId: CLIP_MENU_ITEM_ID, frameId: 3, selectionText: "fallback text", ...overrides };
}

function buildChromeStub({ pageSelection = "selected text", responseStatus = 201, responseBody = "{}" } = {}) {
  return {
    scripting: { executeScript: vi.fn().mockResolvedValue([{ result: pageSelection }]) },
    action: {
      setBadgeText: vi.fn().mockResolvedValue(undefined),
      setBadgeBackgroundColor: vi.fn().mockResolvedValue(undefined),
      getBadgeText: vi.fn().mockResolvedValue("✓"),
    },
    notifications: { create: vi.fn().mockResolvedValue("") },
    storage: { set: vi.fn().mockResolvedValue(undefined), remove: vi.fn().mockResolvedValue(undefined) },
    fetch: vi.fn().mockResolvedValue(new Response(responseBody, { status: responseStatus })),
  };
}

function sentRequest(deps) {
  const [url, init] = deps.fetch.mock.calls[0];
  return { url, init, body: JSON.parse(init.body) };
}

describe("clipSelection", () => {
  test("ignores clicks on other menu items", async () => {
    const deps = buildChromeStub();

    await clipSelection(deps, buildClickInfo({ menuItemId: "something-else" }), TAB);

    expect(deps.fetch).not.toHaveBeenCalled();
  });

  describe("reading the selection", () => {
    test("reads the selection from the clicked frame of the clicked tab", async () => {
      const deps = buildChromeStub();

      await clipSelection(deps, buildClickInfo({ frameId: 3 }), TAB);

      expect(deps.scripting.executeScript).toHaveBeenCalledWith(
        expect.objectContaining({ target: { tabId: 7, frameIds: [3] } }),
      );
    });

    test("injects a function that returns the page's selection as text", async () => {
      const deps = buildChromeStub();
      vi.stubGlobal("getSelection", () => ({ toString: () => "page selection" }));

      await clipSelection(deps, buildClickInfo(), TAB);

      const [{ func }] = deps.scripting.executeScript.mock.calls[0];
      const selection = func();
      vi.unstubAllGlobals();
      expect(selection).toBe("page selection");
    });

    test("reads the selection from the top frame when the click names no frame", async () => {
      const deps = buildChromeStub();

      await clipSelection(deps, buildClickInfo({ frameId: undefined }), TAB);

      expect(deps.scripting.executeScript).toHaveBeenCalledWith(
        expect.objectContaining({ target: { tabId: 7, frameIds: [0] } }),
      );
    });

    test("keeps line breaks and surrounding whitespace of the page selection", async () => {
      const deps = buildChromeStub({ pageSelection: "  first line\nsecond line\n" });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(sentRequest(deps).body.clipping.text).toBe("  first line\nsecond line\n");
    });

    test("falls back to the menu's selection text when the frame cannot be scripted", async () => {
      const deps = buildChromeStub();
      deps.scripting.executeScript.mockRejectedValue(new Error("Cannot access contents of the page"));

      await clipSelection(deps, buildClickInfo({ selectionText: "fallback text" }), TAB);

      expect(sentRequest(deps).body.clipping.text).toBe("fallback text");
    });

    test.each([
      ["empty", [{ result: "" }]],
      ["undefined", [{ result: undefined }]],
      ["missing", []],
    ])("falls back to the menu's selection text when the page selection is %s", async (_label, injectionResults) => {
      const deps = buildChromeStub();
      deps.scripting.executeScript.mockResolvedValue(injectionResults);

      await clipSelection(deps, buildClickInfo({ selectionText: "fallback text" }), TAB);

      expect(sentRequest(deps).body.clipping.text).toBe("fallback text");
    });
  });

  describe("sending the clipping", () => {
    test("POSTs JSON to the clippings API with the session cookie", async () => {
      const deps = buildChromeStub();

      await clipSelection(deps, buildClickInfo(), TAB);

      const { url, init } = sentRequest(deps);
      expect(url).toBe(`${BASE_URL}/api/v1/clippings`);
      expect(init.method).toBe("POST");
      expect(init.credentials).toBe("include");
      expect(init.headers).toMatchObject({ "Content-Type": "application/json" });
    });

    test("sends only the text and the tab's url and title, leaving host and time to the server", async () => {
      const deps = buildChromeStub({ pageSelection: "selected text" });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(sentRequest(deps).body).toEqual({
        clipping: { text: "selected text", url: "https://example.com/article", title: "An article" },
      });
    });

    test("sends no Authorization header", async () => {
      const deps = buildChromeStub();

      await clipSelection(deps, buildClickInfo(), TAB);

      const headerNames = Object.keys(sentRequest(deps).init.headers).map((name) => name.toLowerCase());
      expect(headerNames).not.toContain("authorization");
    });

    test("sends one request per click, so clipping the same text twice creates two clippings", async () => {
      const deps = buildChromeStub();

      await clipSelection(deps, buildClickInfo(), TAB);
      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.fetch).toHaveBeenCalledTimes(2);
    });
  });

  describe("reporting the outcome", () => {
    beforeEach(() => vi.useFakeTimers());
    afterEach(() => vi.useRealTimers());

    test("reports a saved clipping when the API answers 201", async () => {
      const deps = buildChromeStub({ responseStatus: 201 });

      const outcome = await clipSelection(deps, buildClickInfo(), TAB);

      expect(outcome).toEqual({ saved: true });
    });

    test("shows a green ✓ badge on the clicked tab after saving", async () => {
      const deps = buildChromeStub({ responseStatus: 201 });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "✓" });
      expect(deps.action.setBadgeBackgroundColor).toHaveBeenCalledWith(expect.objectContaining({ tabId: 7 }));
    });

    test("clears the ✓ badge after the configured delay", async () => {
      const deps = buildChromeStub({ responseStatus: 201 });
      await clipSelection(deps, buildClickInfo(), TAB);

      await vi.advanceTimersByTimeAsync(BADGE_CLEAR_DELAY_MS - 1);
      expect(deps.action.setBadgeText).not.toHaveBeenCalledWith({ tabId: 7, text: "" });

      await vi.advanceTimersByTimeAsync(1);
      expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "" });
      expect(BADGE_CLEAR_DELAY_MS).toBe(3000);
    });

    test("ignores a failure to clear the badge when the tab is already closed", async () => {
      const deps = buildChromeStub({ responseStatus: 201 });
      await clipSelection(deps, buildClickInfo(), TAB);
      // A plain function, because vi.fn observes returned promises and would hide an unhandled rejection.
      deps.action.setBadgeText = () => Promise.reject(new Error("No tab with id: 7"));
      deps.action.getBadgeText = () => Promise.reject(new Error("No tab with id: 7"));
      const unhandledRejection = vi.fn();
      process.on("unhandledRejection", unhandledRejection);

      try {
        vi.advanceTimersByTime(BADGE_CLEAR_DELAY_MS);
        // Give Node a real turn so an unhandled rejection is reported before checking.
        vi.useRealTimers();
        await new Promise((resolve) => setTimeout(resolve, 0));
      } finally {
        process.off("unhandledRejection", unhandledRejection);
      }

      expect(unhandledRejection).not.toHaveBeenCalled();
    });

    test("forgets the last clip failure after saving", async () => {
      const deps = buildChromeStub({ responseStatus: 201 });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.storage.remove).toHaveBeenCalledWith(LAST_CLIP_FAILURE_KEY);
      expect(deps.storage.set).not.toHaveBeenCalled();
    });

    test("shows no notification after saving", async () => {
      const deps = buildChromeStub({ responseStatus: 201 });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.notifications.create).not.toHaveBeenCalled();
    });
  });

  describe("reporting a failure", () => {
    const UNREACHABLE = "Clippy could not be reached.";
    const NOT_LOGGED_IN = "You are not logged in to Clippy. Click here to log in.";
    const TOO_LONG = "The selection is too long to clip.";
    const BLANK = "There is no text to clip.";
    const NOT_SAVED = "The clip could not be saved.";

    const validationErrors = (errors) => JSON.stringify({ errors });

    // [label, status, body, reason, message]
    const FAILURES = [
      ["401 unauthenticated", 401, JSON.stringify({ error: "unauthenticated" }), "unauthenticated", NOT_LOGGED_IN],
      ["401 with a non-JSON body", 401, "<html>Login</html>", "unauthenticated", NOT_LOGGED_IN],
      [
        "422 text too_long",
        422,
        validationErrors({ text: [{ error: "too_long", count: 50000 }] }),
        "too_long",
        TOO_LONG,
      ],
      [
        "422 text too_long with a url error",
        422,
        validationErrors({ text: [{ error: "too_long", count: 50000 }], url: [{ error: "invalid" }] }),
        "too_long",
        TOO_LONG,
      ],
      ["422 text blank", 422, validationErrors({ text: [{ error: "blank" }] }), "blank", BLANK],
      [
        "422 text blank with a url error",
        422,
        validationErrors({ url: [{ error: "blank" }], text: [{ error: "blank" }] }),
        "blank",
        BLANK,
      ],
      ["403 forbidden origin", 403, JSON.stringify({ error: "forbidden_origin" }), "failed", NOT_SAVED],
      ["400 bad request", 400, JSON.stringify({ error: "bad_request" }), "failed", NOT_SAVED],
      ["404", 404, "Not Found", "failed", NOT_SAVED],
      ["500", 500, "{}", "failed", NOT_SAVED],
      ["503", 503, "Service Unavailable", "failed", NOT_SAVED],
      ["200 instead of 201", 200, "{}", "failed", NOT_SAVED],
      ["422 url blank only", 422, validationErrors({ url: [{ error: "blank" }] }), "failed", NOT_SAVED],
      ["422 url invalid only", 422, validationErrors({ url: [{ error: "invalid" }] }), "failed", NOT_SAVED],
      ["422 unknown text code", 422, validationErrors({ text: [{ error: "taken" }] }), "failed", NOT_SAVED],
      ["422 non-JSON body", 422, "Unprocessable", "failed", NOT_SAVED],
      ["422 JSON without errors", 422, JSON.stringify({ error: "nope" }), "failed", NOT_SAVED],
      ["422 JSON null", 422, "null", "failed", NOT_SAVED],
      ["422 text errors not an array", 422, validationErrors({ text: "too_long" }), "failed", NOT_SAVED],
      ["422 text error entries not objects", 422, validationErrors({ text: ["too_long", null] }), "failed", NOT_SAVED],
    ].map(([label, status, body, reason, message]) => ({ label, status, body, reason, message }));

    test.each(FAILURES)("reports $label as its failure reason", async ({ status, body, reason }) => {
      const deps = buildChromeStub({ responseStatus: status, responseBody: body });

      const outcome = await clipSelection(deps, buildClickInfo(), TAB);

      expect(outcome).toEqual({ saved: false, reason });
    });

    test.each(FAILURES)("notifies once about $label", async ({ status, body, reason, message }) => {
      const deps = buildChromeStub({ responseStatus: status, responseBody: body });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.notifications.create).toHaveBeenCalledExactlyOnceWith(
        expect.stringMatching(new RegExp(`^clippy-${reason}-.+`)),
        { type: "basic", title: "Clippy", iconUrl: "icons/icon-128.png", message },
      );
    });

    test.each(FAILURES)("remembers $label as the last clip failure", async ({ status, body, reason }) => {
      const deps = buildChromeStub({ responseStatus: status, responseBody: body });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.storage.set).toHaveBeenCalledWith({ [LAST_CLIP_FAILURE_KEY]: reason });
      expect(deps.storage.remove).not.toHaveBeenCalled();
    });

    test("shows a red ! badge on the clicked tab that stays, in case notifications are blocked", async () => {
      vi.useFakeTimers();
      try {
        const deps = buildChromeStub({ responseStatus: 500 });

        await clipSelection(deps, buildClickInfo(), TAB);
        await vi.advanceTimersByTimeAsync(10 * BADGE_CLEAR_DELAY_MS);

        expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "!" });
        expect(deps.action.setBadgeBackgroundColor).toHaveBeenCalledWith({ tabId: 7, color: "#c62828" });
        expect(deps.action.setBadgeText).not.toHaveBeenCalledWith({ tabId: 7, text: "" });
      } finally {
        vi.useRealTimers();
      }
    });

    test("keeps the ! badge when a ✓ from an earlier clip would have cleared", async () => {
      vi.useFakeTimers();
      try {
        const deps = buildChromeStub({ responseStatus: 201 });
        await clipSelection(deps, buildClickInfo(), TAB);
        deps.fetch.mockResolvedValue(new Response("{}", { status: 500 }));
        await clipSelection(deps, buildClickInfo(), TAB);
        deps.action.getBadgeText.mockResolvedValue("!");

        await vi.advanceTimersByTimeAsync(BADGE_CLEAR_DELAY_MS);

        expect(deps.action.setBadgeText).not.toHaveBeenCalledWith({ tabId: 7, text: "" });
      } finally {
        vi.useRealTimers();
      }
    });

    test("notifies once that Clippy could not be reached when the request fails", async () => {
      const deps = buildChromeStub();
      deps.fetch.mockRejectedValue(new TypeError("Failed to fetch"));

      const outcome = await clipSelection(deps, buildClickInfo(), TAB);

      expect(outcome).toEqual({ saved: false, reason: "unreachable" });
      expect(deps.notifications.create).toHaveBeenCalledExactlyOnceWith(
        expect.stringMatching(/^clippy-unreachable-.+/),
        expect.objectContaining({ message: UNREACHABLE }),
      );
      expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "!" });
    });

    test("gives every notification its own id, so a new failure does not replace an earlier one", async () => {
      const deps = buildChromeStub({ responseStatus: 500 });

      await clipSelection(deps, buildClickInfo(), TAB);
      await clipSelection(deps, buildClickInfo(), TAB);

      const [[firstId], [secondId]] = deps.notifications.create.mock.calls;
      expect(firstId).not.toBe(secondId);
    });

    test("does not retry a failed clip later", async () => {
      vi.useFakeTimers();
      try {
        const deps = buildChromeStub();
        deps.fetch.mockRejectedValue(new TypeError("Failed to fetch"));

        await clipSelection(deps, buildClickInfo(), TAB);
        await vi.advanceTimersByTimeAsync(10 * 60 * 1000);

        expect(deps.fetch).toHaveBeenCalledOnce();
      } finally {
        vi.useRealTimers();
      }
    });

    test("does not queue a failed clip, so the next click sends only its own selection", async () => {
      const deps = buildChromeStub();
      deps.fetch.mockRejectedValueOnce(new TypeError("Failed to fetch"));
      deps.scripting.executeScript
        .mockResolvedValueOnce([{ result: "first selection" }])
        .mockResolvedValueOnce([{ result: "second selection" }]);

      await clipSelection(deps, buildClickInfo(), TAB);
      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.fetch).toHaveBeenCalledTimes(2);
      const [, secondInit] = deps.fetch.mock.calls[1];
      expect(JSON.parse(secondInit.body).clipping.text).toBe("second selection");
    });

    test.each([
      ["whitespace-only", "\n\n  \t\n"],
      ["over 50,000 characters", "a".repeat(50_001)],
    ])("leaves judging a %s selection to the server", async (_label, selection) => {
      const deps = buildChromeStub({ pageSelection: selection });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(sentRequest(deps).body.clipping.text).toBe(selection);
    });
  });
});
