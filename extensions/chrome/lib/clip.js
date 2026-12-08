// @ts-check
import { BASE_URL } from "../config.js";
import { showSuccessBadge } from "./badge.js";
import { CLIP_MENU_ITEM_ID } from "./menu.js";

/**
 * @typedef {object} ClipDependencies
 * @property {Pick<typeof chrome.scripting, "executeScript">} scripting
 * @property {Pick<typeof chrome.action, "setBadgeText" | "setBadgeBackgroundColor">} action
 * @property {typeof fetch} fetch
 *
 * @typedef {object} ClipOutcome
 * @property {boolean} saved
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
  const outcome = await createClipping(deps.fetch, { text, url: tab.url, title: tab.title });
  if (outcome.saved) await showSuccessBadge(deps.action, tab.id);
  return outcome;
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

/**
 * Authenticates with the web app's session cookie; the host and clipped-at time are derived by the server.
 * @param {typeof fetch} fetch
 * @param {{ text: string | undefined, url: string | undefined, title: string | undefined }} clipping
 * @returns {Promise<ClipOutcome>}
 */
async function createClipping(fetch, clipping) {
  try {
    const response = await fetch(`${BASE_URL}/api/v1/clippings`, {
      method: "POST",
      credentials: "include",
      headers: { "Content-Type": "application/json", Accept: "application/json" },
      body: JSON.stringify({ clipping }),
    });
    return { saved: response.status === 201 };
  } catch {
    return { saved: false };
  }
}
