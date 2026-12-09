// @ts-check
import { BASE_URL } from "../config.js";
import { showFailureBadge, showSuccessBadge } from "./badge.js";
import { forgetLastClipFailure, saveLastClipFailure } from "./last-failure.js";
import { CLIP_MENU_ITEM_ID } from "./menu.js";
import { FailureReason, showFailureNotification } from "./notify.js";

/**
 * @typedef {object} ClipDependencies
 * @property {Pick<typeof chrome.scripting, "executeScript">} scripting
 * @property {import("./badge.js").BadgeAction} action
 * @property {Pick<typeof chrome.notifications, "create">} notifications
 * @property {Pick<chrome.storage.StorageArea, "set" | "remove">} storage the side panel reads the last failure there
 * @property {typeof fetch} fetch
 *
 * @typedef {{ saved: true } | { saved: false, reason: FailureReason }} ClipOutcome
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
  if (outcome.saved) {
    await Promise.all([showSuccessBadge(deps.action, tab.id), forgetLastClipFailure(deps.storage)]);
  } else {
    // Each channel is reported independently, because notifications may be blocked by the OS.
    await Promise.all([
      showFailureNotification(deps.notifications, outcome.reason),
      showFailureBadge(deps.action, tab.id),
      saveLastClipFailure(deps.storage, outcome.reason),
    ]);
  }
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
  let response;
  try {
    response = await fetch(`${BASE_URL}/api/v1/clippings`, {
      method: "POST",
      credentials: "include",
      headers: { "Content-Type": "application/json", Accept: "application/json" },
      body: JSON.stringify({ clipping }),
    });
  } catch {
    return { saved: false, reason: FailureReason.Unreachable };
  }
  if (response.status === 201) return { saved: true };
  return { saved: false, reason: await findFailureReason(response) };
}

/**
 * Maps a rejection to a reason using the API error contract. The blank and length rules stay on the server.
 * @param {Response} response
 * @returns {Promise<FailureReason>}
 */
async function findFailureReason(response) {
  if (response.status === 401) return FailureReason.Unauthenticated;
  if (response.status === 422) return findTextErrorReason(await readJsonBody(response));
  return FailureReason.Failed;
}

/**
 * Only text errors have their own message; url errors and unknown codes fall back to the generic one.
 * @param {any} body a 422 body, `{ errors: { text: [{ error: "<code>" }] } }` when well formed
 * @returns {FailureReason}
 */
function findTextErrorReason(body) {
  const textErrors = body?.errors?.text;
  if (!Array.isArray(textErrors)) return FailureReason.Failed;

  const codes = textErrors.map((detail) => detail?.error);
  if (codes.includes("too_long")) return FailureReason.TooLong;
  if (codes.includes("blank")) return FailureReason.Blank;
  return FailureReason.Failed;
}

/** @param {Response} response */
async function readJsonBody(response) {
  try {
    return await response.json();
  } catch {
    return undefined;
  }
}
