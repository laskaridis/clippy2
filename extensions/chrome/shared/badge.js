// @ts-check
import { BADGE_CLEAR_DELAY_MS } from "../config.js";

const SUCCESS_BADGE_TEXT = "✓";
const SUCCESS_BADGE_COLOR = "#2e7d32";
const FAILURE_BADGE_TEXT = "!";
const FAILURE_BADGE_COLOR = "#c62828";

/** @typedef {Pick<typeof chrome.action, "setBadgeText" | "setBadgeBackgroundColor" | "getBadgeText">} BadgeAction */

/**
 * Shows a ✓ badge on the tab's extension icon and clears it after a short delay.
 * @param {BadgeAction} action
 * @param {number} tabId
 */
export async function showSuccessBadge(action, tabId) {
  await action.setBadgeBackgroundColor({ tabId, color: SUCCESS_BADGE_COLOR });
  await action.setBadgeText({ tabId, text: SUCCESS_BADGE_TEXT });
  setTimeout(() => clearSuccessBadge(action, tabId), BADGE_CLEAR_DELAY_MS);
}

/**
 * Shows a ! badge on the tab's extension icon until the next clip on the tab or the side panel opens, so a failure
 * is noticed even when notifications are blocked.
 * @param {BadgeAction} action
 * @param {number} tabId
 */
export async function showFailureBadge(action, tabId) {
  await action.setBadgeBackgroundColor({ tabId, color: FAILURE_BADGE_COLOR });
  await action.setBadgeText({ tabId, text: FAILURE_BADGE_TEXT });
}

/**
 * Clears the badge of the tab the side panel is shown next to.
 * @param {Pick<typeof chrome.tabs, "query">} tabs
 * @param {Pick<typeof chrome.action, "setBadgeText">} action
 */
export async function clearActiveTabBadge(tabs, action) {
  const [tab] = await tabs.query({ active: true, currentWindow: true });
  if (tab?.id !== undefined) await action.setBadgeText({ tabId: tab.id, text: "" });
}

/**
 * A later failed clip on the tab may have replaced the ✓ with a !, which must stay.
 * @param {BadgeAction} action
 * @param {number} tabId
 */
async function clearSuccessBadge(action, tabId) {
  try {
    if ((await action.getBadgeText({ tabId })) !== SUCCESS_BADGE_TEXT) return;
    await action.setBadgeText({ tabId, text: "" });
  } catch {
    // The tab may have been closed meanwhile, and then there is no badge left to clear.
  }
}
