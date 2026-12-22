import { describe, expect, test, vi } from "vitest";
import { clipSelection } from "../background/clip.js";
import { CLIP_MENU_ITEM_ID } from "../background/menu.js";
import { handleNotificationClick } from "../background/notifications.js";
import { BASE_URL, LOGIN_URL } from "../config.js";

function buildChromeStub() {
  return {
    notifications: { clear: vi.fn().mockResolvedValue(true) },
    tabs: { create: vi.fn().mockResolvedValue({}) },
  };
}

async function findNotificationIdForFailedClip(reason) {
  const deps = {
    scripting: { executeScript: vi.fn().mockResolvedValue([{ result: "selected text" }]) },
    action: { setBadgeText: vi.fn(), setBadgeBackgroundColor: vi.fn(), getBadgeText: vi.fn() },
    notifications: { create: vi.fn().mockResolvedValue("") },
    storage: { set: vi.fn() },
    api: { createClipping: vi.fn().mockResolvedValue({ ok: false, reason }) },
  };
  await clipSelection(deps, { menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 }, { id: 1, url: "https://a.b/" });
  return deps.notifications.create.mock.calls[0][0];
}

describe("handleNotificationClick", () => {
  test("opens the login page in a new tab and dismisses the notification for a not-logged-in failure", async () => {
    const deps = buildChromeStub();
    const notificationId = await findNotificationIdForFailedClip("unauthenticated");

    await handleNotificationClick(deps, notificationId);

    expect(deps.tabs.create).toHaveBeenCalledExactlyOnceWith({ url: LOGIN_URL });
    expect(deps.notifications.clear).toHaveBeenCalledWith(notificationId);
  });

  test("needs only the notification id, so clicks still work after the service worker restarts", async () => {
    vi.resetModules();
    const { handleNotificationClick: handleClickAfterRestart } = await import("../background/notifications.js");
    const deps = buildChromeStub();

    await handleClickAfterRestart(deps, "clippy-unauthenticated-3f1c2a9e-0000-4000-8000-000000000000");

    expect(deps.tabs.create).toHaveBeenCalledWith({ url: LOGIN_URL });
  });

  test.each(["unreachable", "too_long", "blank", "failed"])(
    "opens nothing for the notification of a clip that failed as %s",
    async (reason) => {
      const deps = buildChromeStub();
      const notificationId = await findNotificationIdForFailedClip(reason);

      await handleNotificationClick(deps, notificationId);

      expect(deps.tabs.create).not.toHaveBeenCalled();
      expect(deps.notifications.clear).not.toHaveBeenCalled();
    },
  );

  test.each(["some-other-extension-notification", "unauthenticated"])(
    "opens nothing for the notification %s",
    async (notificationId) => {
      const deps = buildChromeStub();

      await handleNotificationClick(deps, notificationId);

      expect(deps.tabs.create).not.toHaveBeenCalled();
      expect(deps.notifications.clear).not.toHaveBeenCalled();
    },
  );
});

test("LOGIN_URL is the web app's login page", () => {
  expect(LOGIN_URL).toBe(`${BASE_URL}/users/sign_in`);
});
