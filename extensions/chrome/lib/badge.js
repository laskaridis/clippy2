// @ts-check
import { BADGE_CLEAR_DELAY_MS } from "../config.js";

const SUCCESS_BADGE_TEXT = "✓";
const SUCCESS_BADGE_COLOR = "#2e7d32";

/**
 * Shows a ✓ badge on the tab's extension icon and clears it after a short delay.
 * @param {Pick<typeof chrome.action, "setBadgeText" | "setBadgeBackgroundColor">} action
 * @param {number} tabId
 */
export async function showSuccessBadge(action, tabId) {
  await action.setBadgeBackgroundColor({ tabId, color: SUCCESS_BADGE_COLOR });
  await action.setBadgeText({ tabId, text: SUCCESS_BADGE_TEXT });
  setTimeout(() => clearBadge(action, tabId), BADGE_CLEAR_DELAY_MS);
}

/**
 * @param {Pick<typeof chrome.action, "setBadgeText">} action
 * @param {number} tabId
 */
function clearBadge(action, tabId) {
  // The tab may have been closed meanwhile, and then there is no badge left to clear.
  action.setBadgeText({ tabId, text: "" }).catch(() => {});
}
