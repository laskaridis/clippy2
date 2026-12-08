// @ts-check

export const CLIP_MENU_ITEM_ID = "clip-to-clippy";

/**
 * Registers the "Clip to Clippy" item, shown only for text selections on web pages.
 * @param {Pick<typeof chrome.contextMenus, "removeAll" | "create">} contextMenus
 */
export async function registerClipMenu(contextMenus) {
  // Items persist across updates and reloads; creating an existing id again fails.
  await contextMenus.removeAll();
  contextMenus.create({
    id: CLIP_MENU_ITEM_ID,
    title: "Clip to Clippy",
    contexts: ["selection"],
    documentUrlPatterns: ["http://*/*", "https://*/*"],
  });
}
