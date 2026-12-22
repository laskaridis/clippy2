import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { CLIP_MENU_ITEM_ID } from "../background/menu.js";
import { LOGIN_URL } from "../config.js";
import { findLastClip } from "../shared/last-clip.js";

const CLICK = { menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 };
const TAB = { id: 1, url: "https://a.b/" };

function buildChromeGlobalStub() {
  const listeners = {};
  const storedItems = {};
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
      storage: {
        session: {
          get: async (key) => ({ [key]: storedItems[key] }),
          set: async (items) => void Object.assign(storedItems, items),
        },
      },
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

describe("service worker", () => {
  let stub;

  beforeEach(async () => {
    vi.resetModules();
    stub = buildChromeGlobalStub();
    vi.stubGlobal("chrome", stub.chrome);
    vi.stubGlobal("fetch", vi.fn().mockResolvedValue(new Response("{}", { status: 201 })));
    await import("../background/service-worker.js");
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
    await stub.listeners.clicked(CLICK, TAB);

    expect(fetch).toHaveBeenCalledOnce();
  });

  test("ignores a menu click without a tab", async () => {
    await stub.listeners.clicked(CLICK, undefined);

    expect(fetch).not.toHaveBeenCalled();
    expect(stub.chrome.notifications.create).not.toHaveBeenCalled();
    expect(await findLastClip(stub.chrome.storage.session)).toBeUndefined();
  });

  test("passes chrome.notifications to clipping, so failures are notified", async () => {
    fetch.mockResolvedValue(new Response("{}", { status: 500 }));

    await stub.listeners.clicked(CLICK, TAB);

    expect(stub.chrome.notifications.create).toHaveBeenCalledOnce();
  });

  test.each([
    [201, { saved: true, url: TAB.url }],
    [500, { saved: false, reason: "failed" }],
  ])("records a clip answered with %i in session storage, where the side panel finds it", async (status, outcome) => {
    fetch.mockResolvedValue(new Response("{}", { status }));

    await stub.listeners.clicked(CLICK, TAB);

    expect(await findLastClip(stub.chrome.storage.session)).toMatchObject(outcome);
  });

  test("listens for notification clicks as soon as the worker starts, and opens tabs through chrome.tabs", async () => {
    await stub.listeners.notificationClicked("clippy-unauthenticated-1");

    expect(stub.chrome.tabs.create).toHaveBeenCalledWith({ url: LOGIN_URL });
    expect(stub.chrome.notifications.clear).toHaveBeenCalledWith("clippy-unauthenticated-1");
  });
});

test("modules other than entry points load without a global chrome, so their dependencies are injected", async () => {
  vi.resetModules();
  expect(globalThis.chrome).toBeUndefined();

  await expect(import("../background/clip.js")).resolves.toBeDefined();
  await expect(import("../background/menu.js")).resolves.toBeDefined();
  await expect(import("../background/notifications.js")).resolves.toBeDefined();
  await expect(import("../shared/api.js")).resolves.toBeDefined();
  await expect(import("../shared/badge.js")).resolves.toBeDefined();
  await expect(import("../shared/failure-messages.js")).resolves.toBeDefined();
  await expect(import("../shared/last-clip.js")).resolves.toBeDefined();
  await expect(import("../sidepanel/clippings.js")).resolves.toBeDefined();
  await expect(import("../sidepanel/messages.js")).resolves.toBeDefined();
});
