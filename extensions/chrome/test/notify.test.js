import { describe, expect, test, vi } from "vitest";
import { LOGIN_URL } from "../config.js";
import { clipSelection } from "../lib/clip.js";
import { CLIP_MENU_ITEM_ID } from "../lib/menu.js";
import { describeFailureReason, FailureReason, handleNotificationClick } from "../lib/notify.js";

function buildChromeStub() {
  return {
    notifications: { clear: vi.fn().mockResolvedValue(true) },
    tabs: { create: vi.fn().mockResolvedValue({}) },
  };
}

async function findNotificationIdForFailedClip(responseStatus) {
  const deps = {
    scripting: { executeScript: vi.fn().mockResolvedValue([{ result: "selected text" }]) },
    action: { setBadgeText: vi.fn(), setBadgeBackgroundColor: vi.fn(), getBadgeText: vi.fn() },
    notifications: { create: vi.fn().mockResolvedValue("") },
    storage: { set: vi.fn(), remove: vi.fn() },
    fetch: vi.fn().mockResolvedValue(new Response("{}", { status: responseStatus })),
  };
  await clipSelection(deps, { menuItemId: CLIP_MENU_ITEM_ID, frameId: 0 }, { id: 1, url: "https://a.b/" });
  return deps.notifications.create.mock.calls[0][0];
}

describe("handleNotificationClick", () => {
  test("opens the login page in a new tab and dismisses the notification for a not-logged-in failure", async () => {
    const deps = buildChromeStub();
    const notificationId = await findNotificationIdForFailedClip(401);

    await handleNotificationClick(deps, notificationId);

    expect(deps.tabs.create).toHaveBeenCalledOnce();
    expect(deps.tabs.create).toHaveBeenCalledWith({ url: LOGIN_URL });
    expect(deps.notifications.clear).toHaveBeenCalledWith(notificationId);
  });

  test("needs only the notification id, so clicks still work after the service worker restarts", async () => {
    vi.resetModules();
    const { handleNotificationClick: handleClickAfterRestart } = await import("../lib/notify.js");
    const deps = buildChromeStub();

    await handleClickAfterRestart(deps, "clippy-unauthenticated-3f1c2a9e-0000-4000-8000-000000000000");

    expect(deps.tabs.create).toHaveBeenCalledWith({ url: LOGIN_URL });
  });

  test.each([403, 422, 500])("opens nothing for the failure notification of a %i answer", async (status) => {
    const deps = buildChromeStub();
    const notificationId = await findNotificationIdForFailedClip(status);

    await handleNotificationClick(deps, notificationId);

    expect(deps.tabs.create).not.toHaveBeenCalled();
  });

  test.each([
    "clippy-unreachable-1",
    "clippy-too_long-1",
    "clippy-blank-1",
    "clippy-failed-1",
    "some-other-extension-notification",
    "unauthenticated",
  ])("opens nothing for the notification %s", async (notificationId) => {
    const deps = buildChromeStub();

    await handleNotificationClick(deps, notificationId);

    expect(deps.tabs.create).not.toHaveBeenCalled();
    expect(deps.notifications.clear).not.toHaveBeenCalled();
  });
});

describe("describeFailureReason", () => {
  test.each([
    [FailureReason.Unreachable, "Clippy could not be reached."],
    [FailureReason.Unauthenticated, "You are not logged in to Clippy."],
    [FailureReason.TooLong, "The selection is too long to clip."],
    [FailureReason.Blank, "There is no text to clip."],
    [FailureReason.Failed, "The clip could not be saved."],
  ])("describes %s without asking for a click", (reason, text) => {
    expect(describeFailureReason(reason)).toBe(text);
  });
});

test("LOGIN_URL is the web app's login page", async () => {
  const { BASE_URL } = await import("../config.js");
  expect(LOGIN_URL).toBe(`${BASE_URL}/session/new`);
});
