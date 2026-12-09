// @vitest-environment jsdom
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { LOGIN_URL } from "../config.js";
import { LAST_CLIP_FAILURE_KEY } from "../lib/last-failure.js";

const PANEL_BODY = new DOMParser().parseFromString(
  readFileSync(join(import.meta.dirname, "../sidepanel.html"), "utf8"),
  "text/html",
).body;

function buildChromeGlobalStub({ lastFailure } = {}) {
  const storageListeners = [];
  return {
    storageListeners,
    chrome: {
      storage: {
        session: {
          get: vi.fn().mockResolvedValue(lastFailure ? { [LAST_CLIP_FAILURE_KEY]: lastFailure } : {}),
          onChanged: { addListener: vi.fn((listener) => storageListeners.push(listener)) },
        },
      },
      tabs: {
        create: vi.fn().mockResolvedValue({}),
        query: vi.fn().mockResolvedValue([{ id: 4 }]),
      },
      action: { setBadgeText: vi.fn().mockResolvedValue(undefined) },
    },
  };
}

async function openPanel({ sessionStatus = 204, lastFailure } = {}) {
  const stub = buildChromeGlobalStub({ lastFailure });
  vi.stubGlobal("chrome", stub.chrome);
  vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response(null, { status: sessionStatus })));
  await import("../sidepanel.js");
  await vi.waitFor(() => expect(fetch).toHaveBeenCalled());
  await new Promise((resolve) => setTimeout(resolve));
  return stub;
}

const main = () => document.querySelector("main");
const alert = () => document.querySelector("[role=alert]");

describe("sidepanel.js", () => {
  beforeEach(() => {
    vi.resetModules();
    document.body.replaceChildren(...document.importNode(PANEL_BODY, true).childNodes);
  });

  afterEach(() => vi.unstubAllGlobals());

  describe("session state", () => {
    test("shows nothing in the panel when the user is logged in", async () => {
      await openPanel({ sessionStatus: 204 });

      expect(main().children).toHaveLength(0);
    });

    test("offers a log in button that opens the login page when the user is logged out", async () => {
      const stub = await openPanel({ sessionStatus: 401 });

      const button = main().querySelector("button");
      expect(button?.textContent).toBe("Log in");

      button?.click();

      expect(stub.chrome.tabs.create).toHaveBeenCalledWith({ url: LOGIN_URL });
    });

    test("says the web app could not be reached when it does not answer", async () => {
      await openPanel({ sessionStatus: 500 });

      expect(main().textContent).toBe("Clippy could not be reached.");
    });

    test("checks the session again when the panel regains focus", async () => {
      await openPanel({ sessionStatus: 204 });
      fetch.mockResolvedValue(new Response(null, { status: 401 }));

      window.dispatchEvent(new Event("focus"));

      await vi.waitFor(() => expect(main().querySelector("button")?.textContent).toBe("Log in"));
    });
  });

  describe("last clip failure", () => {
    test("hides the alert when no clip has failed", async () => {
      await openPanel();

      expect(alert().hidden).toBe(true);
      expect(alert().children).toHaveLength(0);
    });

    test("shows the last clip failure and its reason", async () => {
      await openPanel({ lastFailure: "unauthenticated" });

      expect(alert().hidden).toBe(false);
      expect(alert().textContent).toContain("Your last clip was not saved.");
    });

    test("updates the alert when the last clip failure changes or is forgotten", async () => {
      const stub = await openPanel();
      const [listener] = stub.storageListeners;

      listener({ [LAST_CLIP_FAILURE_KEY]: { newValue: "unreachable" } });
      expect(alert().hidden).toBe(false);

      listener({ [LAST_CLIP_FAILURE_KEY]: { newValue: undefined } });
      expect(alert().hidden).toBe(true);
    });
  });

  test("clears the badge of the active tab, since the panel now shows any failure", async () => {
    const stub = await openPanel();

    expect(stub.chrome.action.setBadgeText).toHaveBeenCalledWith({ tabId: 4, text: "" });
  });

  test("logs a failure to clear the badge instead of leaving it unhandled", async () => {
    const error = new Error("No tab");
    const consoleError = vi.spyOn(console, "error").mockImplementation(() => {});
    vi.stubGlobal("chrome", buildChromeGlobalStub().chrome);
    chrome.tabs.query.mockRejectedValue(error);
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response(null, { status: 204 })));

    await import("../sidepanel.js");

    await vi.waitFor(() => expect(consoleError).toHaveBeenCalledWith(error));
    consoleError.mockRestore();
  });

  test("closes the panel when the close button is clicked", async () => {
    const close = vi.spyOn(window, "close").mockImplementation(() => {});
    await openPanel();

    document.querySelector("#close")?.click();

    expect(close).toHaveBeenCalledOnce();
    close.mockRestore();
  });
});
