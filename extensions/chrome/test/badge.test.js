import { expect, test, vi } from "vitest";
import { clearActiveTabBadge } from "../shared/badge.js";

test("clears the badge of the active tab in the current window", async () => {
  const tabs = { query: vi.fn().mockResolvedValue([{ id: 7 }]) };
  const action = { setBadgeText: vi.fn().mockResolvedValue(undefined) };

  await clearActiveTabBadge(tabs, action);

  expect(tabs.query).toHaveBeenCalledWith({ active: true, currentWindow: true });
  expect(action.setBadgeText).toHaveBeenCalledWith({ tabId: 7, text: "" });
});

test("does nothing when there is no active tab", async () => {
  const tabs = { query: vi.fn().mockResolvedValue([]) };
  const action = { setBadgeText: vi.fn() };

  await clearActiveTabBadge(tabs, action);

  expect(action.setBadgeText).not.toHaveBeenCalled();
});
