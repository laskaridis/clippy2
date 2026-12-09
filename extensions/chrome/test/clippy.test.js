import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { LOGIN_URL } from "../config.js";
import { CLIP_MENU_ITEM_ID } from "../lib/menu.js";

function buildChromeGlobalStub() {
  const listeners = {};
  const captureListener = (name) => ({ addListener: vi.fn((listener) => (listeners[name] = listener)) });
  return {
    listeners,
    chrome: {
      runtime: { onInstalled: captureListener("installed") },
      contextMenus: {
        onClicked: captureListener("clicked"),
        removeAll: vi.fn().mockResolvedValue(undefined),
        create: vi.fn(),
      },
      scripting: { executeScript: vi.fn().mockResolvedValue([{ result: "selected text" }]) },
      action: {
        setBadgeText: vi.fn().mockResolvedValue(undefined),
        setBadgeBackgroundColor: vi.fn(),
        getBadgeText: vi.fn().mockResolvedValue(""),
      },
      storage: { session: { set: vi.fn().mockResolvedValue(undefined), remove: vi.fn().mockResolvedValue(undefined) } },
      notifications: {
        onClicked: captureListener("notificationClicked"),
        create: vi.fn().mockResolvedValue(""),
        clear: vi.fn().mockResolvedValue(true),
      },
      tabs: { create: vi.fn().mockResolvedValue({}) },
      sidePanel: { setPanelBehavior: vi.fn().mockResolvedValue(undefined) },
    },
  };
}

describe("clippy.js service worker", () => {
  let stub;

  beforeEach(async () => {
    vi.resetModules();
    stub = buildChromeGlobalStub();
    vi.stubGlobal("chrome", stub.chrome);
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response("{}", { status: 201 })));
    await import("../clippy.js");
  });

  afterEach(() => vi.unstubAllGlobals());

  test("opens the side panel when the toolbar icon is clicked", () => {
    expect(stub.chrome.sidePanel.setPanelBehavior).toHaveBeenCalledWith({ openPanelOnActionClick: true });
  });

  test("registers the menu item when the extension is installed or updated", async () => {
    expect(stub.chrome.contextMenus.create).not.toHaveBeenCalled();

    await stub.listeners.installed({ reason: "install" });

    expect(stub.chrome.contextMenus.create).toHaveBeenCalledWith(expect.objectContaining({ id: CLIP_MENU_ITEM_ID }));
  });

  test("listens for menu clicks as soon as the worker starts, so clicks that wake it are handled", async () => {
    await stub.listeners.clicked({ menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 }, { id: 1, url: "https://a.b/" });

    expect(fetch).toHaveBeenCalledOnce();
  });

  test("ignores menu clicks that come with no tab", async () => {
    await stub.listeners.clicked({ menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 }, undefined);

    expect(fetch).not.toHaveBeenCalled();
  });

  test("passes chrome.notifications to clipping, so failures are notified", async () => {
    fetch.mockResolvedValue(new Response("{}", { status: 500 }));

    await stub.listeners.clicked({ menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 }, { id: 1, url: "https://a.b/" });

    expect(stub.chrome.notifications.create).toHaveBeenCalledOnce();
  });

  test("remembers a failure in session storage, so the side panel can show it", async () => {
    fetch.mockResolvedValue(new Response("{}", { status: 500 }));

    await stub.listeners.clicked({ menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 }, { id: 1, url: "https://a.b/" });

    expect(stub.chrome.storage.session.set).toHaveBeenCalledWith({ lastClipFailure: "failed" });
  });

  test("listens for notification clicks as soon as the worker starts, and opens tabs through chrome.tabs", async () => {
    await stub.listeners.notificationClicked("clippy-unauthenticated-1");

    expect(stub.chrome.tabs.create).toHaveBeenCalledWith({ url: LOGIN_URL });
    expect(stub.chrome.notifications.clear).toHaveBeenCalledWith("clippy-unauthenticated-1");
  });
});

describe("lib modules", () => {
  test("import without a global chrome, so their dependencies are injected", async () => {
    vi.resetModules();
    expect(globalThis.chrome).toBeUndefined();

    await expect(import("../lib/clip.js")).resolves.toBeDefined();
    await expect(import("../lib/menu.js")).resolves.toBeDefined();
    await expect(import("../lib/badge.js")).resolves.toBeDefined();
    await expect(import("../lib/notify.js")).resolves.toBeDefined();
    await expect(import("../lib/session.js")).resolves.toBeDefined();
    await expect(import("../lib/last-failure.js")).resolves.toBeDefined();
  });
});
