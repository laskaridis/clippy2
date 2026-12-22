import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { clipSelection } from "../background/clip.js";
import { CLIP_MENU_ITEM_ID } from "../background/menu.js";
import { BADGE_CLEAR_DELAY_MS } from "../config.js";
import { findLastClip } from "../shared/last-clip.js";

const TAB = { id: 7, url: "https://example.com/article?page=2#section", title: "An article" };

function buildClickInfo(overrides = {}) {
  return { menuItemId: CLIP_MENU_ITEM_ID, frameId: 3, selectionText: "fallback text", ...overrides };
}

const SUCCESS = { ok: true };
const buildFailure = (reason) => ({ ok: false, reason });

function buildDeps({ pageSelection = "selected text", result = SUCCESS } = {}) {
  const storedItems = {};
  return {
    scripting: { executeScript: vi.fn().mockResolvedValue([{ result: pageSelection }]) },
    action: {
      setBadgeText: vi.fn().mockResolvedValue(undefined),
      setBadgeBackgroundColor: vi.fn().mockResolvedValue(undefined),
      getBadgeText: vi.fn().mockResolvedValue("✓"),
    },
    notifications: { create: vi.fn().mockResolvedValue("") },
    storage: {
      get: async (key) => ({ [key]: storedItems[key] }),
      set: async (items) => void Object.assign(storedItems, items),
    },
    api: { createClipping: vi.fn().mockResolvedValue(result) },
  };
}

function clippedText(deps) {
  const [{ text }] = deps.api.createClipping.mock.lastCall;
  return text;
}

describe("clipSelection", () => {
  test.each([
    ["on another menu item", { menuItemId: "something-else" }, TAB],
    ["on a tab without an id", {}, { ...TAB, id: undefined }],
  ])("ignores a click %s", async (_label, clickInfo, tab) => {
    const deps = buildDeps();

    const outcome = await clipSelection(deps, buildClickInfo(clickInfo), tab);

    expect(outcome).toBeUndefined();
    expect(deps.api.createClipping).not.toHaveBeenCalled();
    expect(deps.action.setBadgeText).not.toHaveBeenCalled();
    expect(deps.notifications.create).not.toHaveBeenCalled();
    expect(await findLastClip(deps.storage)).toBeUndefined();
  });

  describe("reading the selection", () => {
    test.each([
      ["the clicked frame", 3, 3],
      ["the main frame when the click names none", undefined, 0],
    ])("reads the selection of the clicked tab from %s", async (_label, clickedFrameId, frameId) => {
      const deps = buildDeps();

      await clipSelection(deps, buildClickInfo({ frameId: clickedFrameId }), TAB);

      expect(deps.scripting.executeScript).toHaveBeenCalledWith(
        expect.objectContaining({ target: { tabId: 7, frameIds: [frameId] } }),
      );
    });

    test("injects a function that reads the page's selection", async () => {
      const deps = buildDeps();
      vi.stubGlobal("getSelection", () => ({ toString: () => "page selection" }));

      await clipSelection(deps, buildClickInfo(), TAB);
      const [{ func }] = deps.scripting.executeScript.mock.calls[0];

      expect(func()).toBe("page selection");
      vi.unstubAllGlobals();
    });

    test("keeps line breaks and surrounding whitespace of the page selection", async () => {
      const deps = buildDeps({ pageSelection: "  first line\nsecond line\n" });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(clippedText(deps)).toBe("  first line\nsecond line\n");
    });

    test("falls back to the menu's selection text when the frame cannot be scripted", async () => {
      const deps = buildDeps();
      deps.scripting.executeScript.mockRejectedValue(new Error("Cannot access contents of the page"));

      await clipSelection(deps, buildClickInfo({ selectionText: "fallback text" }), TAB);

      expect(clippedText(deps)).toBe("fallback text");
    });

    test.each([
      ["empty", [{ result: "" }]],
      ["undefined", [{ result: undefined }]],
      ["missing", []],
    ])("falls back to the menu's selection text when the page selection is %s", async (_label, injectionResults) => {
      const deps = buildDeps();
      deps.scripting.executeScript.mockResolvedValue(injectionResults);

      await clipSelection(deps, buildClickInfo({ selectionText: "fallback text" }), TAB);

      expect(clippedText(deps)).toBe("fallback text");
    });
  });

  test("clips the selection with the url and title of the tab", async () => {
    const deps = buildDeps({ pageSelection: "selected text" });

    await clipSelection(deps, buildClickInfo(), TAB);

    expect(deps.api.createClipping).toHaveBeenCalledExactlyOnceWith({
      text: "selected text",
      url: "https://example.com/article?page=2#section",
      title: "An article",
    });
  });

  describe("reporting the outcome", () => {
    beforeEach(() => vi.useFakeTimers());
    afterEach(() => vi.useRealTimers());

    test("tells its caller that the clip was saved", async () => {
      const deps = buildDeps();

      const outcome = await clipSelection(deps, buildClickInfo(), TAB);

      expect(outcome).toEqual({ saved: true });
    });

    test("shows a green ✓ badge on the clicked tab after saving", async () => {
      const deps = buildDeps();

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "✓" });
      expect(deps.action.setBadgeBackgroundColor).toHaveBeenCalledWith({ tabId: 7, color: "#2e7d32" });
    });

    test("clears the ✓ badge after the configured delay", async () => {
      const deps = buildDeps();
      await clipSelection(deps, buildClickInfo(), TAB);

      await vi.advanceTimersByTimeAsync(BADGE_CLEAR_DELAY_MS - 1);
      expect(deps.action.setBadgeText).not.toHaveBeenCalledWith({ tabId: 7, text: "" });

      await vi.advanceTimersByTimeAsync(1);
      expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "" });
      expect(BADGE_CLEAR_DELAY_MS).toBe(3000);
    });

    test("ignores a failure to clear the badge when the tab is already closed", async () => {
      const deps = buildDeps();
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

    test("records a saved clip as the last clip, with the url of its page", async () => {
      const deps = buildDeps();

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(await findLastClip(deps.storage)).toEqual({ id: expect.any(String), saved: true, url: TAB.url });
    });

    test("shows no notification after saving", async () => {
      const deps = buildDeps();

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.notifications.create).not.toHaveBeenCalled();
    });
  });

  describe("reporting a failure", () => {
    // [reason, message]
    const FAILURES = [
      ["unauthenticated", "You are not logged in to Clippy. Click here to log in."],
      ["unreachable", "Clippy could not be reached."],
      ["too_long", "The selection is too long to clip."],
      ["blank", "There is no text to clip."],
      ["failed", "The clip could not be saved."],
    ];

    test.each(FAILURES)("tells its caller that the clip failed as %s", async (reason) => {
      const deps = buildDeps({ result: buildFailure(reason) });

      const outcome = await clipSelection(deps, buildClickInfo(), TAB);

      expect(outcome).toEqual({ saved: false, reason });
    });

    test.each(FAILURES)("notifies once about a clip that failed as %s", async (reason, message) => {
      const deps = buildDeps({ result: buildFailure(reason) });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.notifications.create).toHaveBeenCalledExactlyOnceWith(
        expect.stringMatching(new RegExp(`^clippy-${reason}-.+`)),
        { type: "basic", title: "Clippy", iconUrl: "/icons/icon-128.png", message },
      );
    });

    test.each(FAILURES)("records a clip that failed as %s as the last clip", async (reason) => {
      const deps = buildDeps({ result: buildFailure(reason) });

      await clipSelection(deps, buildClickInfo(), TAB);

      expect(await findLastClip(deps.storage)).toEqual({ id: expect.any(String), saved: false, reason });
    });

    test.each(FAILURES)(
      "shows a red ! badge that stays on the clicked tab for a clip that failed as %s",
      async (reason) => {
        vi.useFakeTimers();
        try {
          const deps = buildDeps({ result: buildFailure(reason) });

          await clipSelection(deps, buildClickInfo(), TAB);
          await vi.advanceTimersByTimeAsync(10 * BADGE_CLEAR_DELAY_MS);

          expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "!" });
          expect(deps.action.setBadgeBackgroundColor).toHaveBeenCalledWith({ tabId: 7, color: "#c62828" });
          expect(deps.action.setBadgeText).not.toHaveBeenCalledWith({ tabId: 7, text: "" });
        } finally {
          vi.useRealTimers();
        }
      },
    );

    test("keeps the ! badge when a ✓ from an earlier clip would have cleared", async () => {
      vi.useFakeTimers();
      try {
        const deps = buildDeps();
        await clipSelection(deps, buildClickInfo(), TAB);
        deps.api.createClipping.mockResolvedValue(buildFailure("failed"));
        await clipSelection(deps, buildClickInfo(), TAB);
        deps.action.getBadgeText.mockResolvedValue("!");

        await vi.advanceTimersByTimeAsync(BADGE_CLEAR_DELAY_MS);

        expect(deps.action.setBadgeText).not.toHaveBeenCalledWith({ tabId: 7, text: "" });
      } finally {
        vi.useRealTimers();
      }
    });

    test("still shows the ! badge and records the failure when notifications are blocked", async () => {
      const deps = buildDeps({ result: buildFailure("failed") });
      deps.notifications.create.mockRejectedValue(new Error("Notifications are blocked"));

      await Promise.allSettled([clipSelection(deps, buildClickInfo(), TAB)]);

      expect(deps.action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "!" });
      expect(await findLastClip(deps.storage)).toMatchObject({ saved: false, reason: "failed" });
    });

    test("gives every notification its own id, so a new failure does not replace an earlier one", async () => {
      const deps = buildDeps({ result: buildFailure("failed") });

      await clipSelection(deps, buildClickInfo(), TAB);
      await clipSelection(deps, buildClickInfo(), TAB);

      const [[firstId], [secondId]] = deps.notifications.create.mock.calls;
      expect(firstId).not.toBe(secondId);
    });

    test("does not queue a failed clip, so the next click sends only its own selection", async () => {
      const deps = buildDeps();
      deps.api.createClipping.mockResolvedValueOnce(buildFailure("unreachable"));
      deps.scripting.executeScript
        .mockResolvedValueOnce([{ result: "first selection" }])
        .mockResolvedValueOnce([{ result: "second selection" }]);

      await clipSelection(deps, buildClickInfo(), TAB);
      await clipSelection(deps, buildClickInfo(), TAB);

      expect(deps.api.createClipping).toHaveBeenCalledTimes(2);
      expect(clippedText(deps)).toBe("second selection");
    });
  });

  test.each([
    ["saved", SUCCESS],
    ["failed", buildFailure("failed")],
  ])("records a %s clip when its tab was closed meanwhile and has no badge", async (_label, result) => {
    const deps = buildDeps({ result });
    deps.action.setBadgeText.mockRejectedValue(new Error("No tab with id: 7"));
    deps.action.setBadgeBackgroundColor.mockRejectedValue(new Error("No tab with id: 7"));

    await Promise.allSettled([clipSelection(deps, buildClickInfo(), TAB)]);

    expect(await findLastClip(deps.storage)).toMatchObject({ saved: result.ok });
  });
});
