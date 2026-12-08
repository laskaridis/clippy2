// @ts-check
import { LOGIN_URL } from "../config.js";

/**
 * Why a clip was not saved.
 * @enum {string}
 */
export const FailureReason = Object.freeze({
  Unreachable: "unreachable",
  Unauthenticated: "unauthenticated",
  TooLong: "too_long",
  Blank: "blank",
  Failed: "failed",
});

const FAILURE_MESSAGES = Object.freeze({
  [FailureReason.Unreachable]: "Clippy could not be reached.",
  [FailureReason.Unauthenticated]: "You are not logged in to Clippy. Click here to log in.",
  [FailureReason.TooLong]: "The selection is too long to clip.",
  [FailureReason.Blank]: "There is no text to clip.",
  [FailureReason.Failed]: "The clip could not be saved.",
});

/**
 * @param {Pick<typeof chrome.notifications, "create">} notifications
 * @param {FailureReason} reason
 */
export async function showFailureNotification(notifications, reason) {
  // The reason goes in the id because a click may wake a new service worker that has no memory of the failure.
  const notificationId = `clippy-${reason}-${crypto.randomUUID()}`;
  await notifications.create(notificationId, {
    type: "basic",
    title: "Clippy",
    iconUrl: "icons/icon-128.png",
    message: FAILURE_MESSAGES[reason],
  });
}

/**
 * Opens the login page when a "not logged in" notification is clicked. Other notifications have no click action.
 * @param {{ notifications: Pick<typeof chrome.notifications, "clear">, tabs: Pick<typeof chrome.tabs, "create"> }} deps
 * @param {string} notificationId
 */
export async function handleNotificationClick(deps, notificationId) {
  if (!isNotLoggedInNotification(notificationId)) return;

  await deps.tabs.create({ url: LOGIN_URL });
  await deps.notifications.clear(notificationId);
}

/** @param {string} notificationId */
function isNotLoggedInNotification(notificationId) {
  return notificationId.startsWith(`clippy-${FailureReason.Unauthenticated}-`);
}
