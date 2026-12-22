// @ts-check
import { showFailureBadge, showSuccessBadge } from "../shared/badge.js";
import { saveLastClip } from "../shared/last-clip.js";
import { CLIP_MENU_ITEM_ID } from "./menu.js";
import { showFailureNotification } from "./notifications.js";

/**
 * @typedef {object} ClipDependencies
 * @property {Pick<typeof chrome.scripting, "executeScript">} scripting
 * @property {import("../shared/badge.js").BadgeAction} action
 * @property {Pick<typeof chrome.notifications, "create">} notifications
 * @property {Pick<chrome.storage.StorageArea, "set">} storage the side panel reads the last clip there
 * @property {Pick<import("../shared/api.js").ClippyApi, "createClipping">} api
 *
 * @typedef {{ saved: true } | { saved: false, reason: import("../shared/api.js").FailureReason }} ClipOutcome
 */

/**
 * Sends the selection behind a "Clip to Clippy" click to the web app and reports the outcome.
 * @param {ClipDependencies} deps
 * @param {chrome.contextMenus.OnClickData} info
 * @param {chrome.tabs.Tab} tab
 * @returns {Promise<ClipOutcome | undefined>} undefined when the click was for another menu item
 */
export async function clipSelection(deps, info, tab) {
  if (info.menuItemId !== CLIP_MENU_ITEM_ID || tab.id === undefined) return undefined;

  const text = await readSelectedText(deps.scripting, info, tab.id);
  const result = await deps.api.createClipping({ text, url: tab.url, title: tab.title });
  if (result.ok) {
    await Promise.all([
      showSuccessBadge(deps.action, tab.id),
      saveLastClip(deps.storage, { saved: true, url: tab.url }),
    ]);
    return { saved: true };
  }

  // Each channel is reported independently, because notifications may be blocked by the OS.
  await Promise.all([
    showFailureNotification(deps.notifications, result.reason),
    showFailureBadge(deps.action, tab.id),
    saveLastClip(deps.storage, { saved: false, reason: result.reason }),
  ]);
  return { saved: false, reason: result.reason };
}

/**
 * Reads the selection from the page because `info.selectionText` loses line breaks. Cross-origin or restricted
 * frames cannot be scripted, so they fall back to it.
 * @param {Pick<typeof chrome.scripting, "executeScript">} scripting
 * @param {chrome.contextMenus.OnClickData} info
 * @param {number} tabId
 * @returns {Promise<string | undefined>}
 */
async function readSelectedText(scripting, info, tabId) {
  try {
    const [injection] = await scripting.executeScript({
      target: { tabId, frameIds: [info.frameId ?? 0] },
      func: () => getSelection()?.toString(),
    });
    return injection?.result || info.selectionText;
  } catch {
    return info.selectionText;
  }
}
