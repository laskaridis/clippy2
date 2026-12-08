import { describe, expect, test, vi } from "vitest";
import { CLIP_MENU_ITEM_ID, registerClipMenu } from "../lib/menu.js";

function buildContextMenusStub() {
  return { removeAll: vi.fn().mockResolvedValue(undefined), create: vi.fn() };
}

describe("registerClipMenu", () => {
  test("creates the Clip to Clippy item once, for selections on http and https pages only", async () => {
    const contextMenus = buildContextMenusStub();

    await registerClipMenu(contextMenus);

    expect(contextMenus.create).toHaveBeenCalledOnce();
    expect(contextMenus.create).toHaveBeenCalledWith({
      id: CLIP_MENU_ITEM_ID,
      title: "Clip to Clippy",
      contexts: ["selection"],
      documentUrlPatterns: ["http://*/*", "https://*/*"],
    });
  });

  test("removes existing items first so reinstalling does not duplicate the item", async () => {
    const contextMenus = buildContextMenusStub();

    await registerClipMenu(contextMenus);

    expect(contextMenus.removeAll.mock.invocationCallOrder[0])
      .toBeLessThan(contextMenus.create.mock.invocationCallOrder[0]);
  });
});
