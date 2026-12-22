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

/** @type {Readonly<Record<FailureReason, string>>} */
const FAILURE_DESCRIPTIONS = Object.freeze({
  [FailureReason.Unreachable]: "Clippy could not be reached.",
  [FailureReason.Unauthenticated]: "You are not logged in to Clippy.",
  [FailureReason.TooLong]: "The selection is too long to clip.",
  [FailureReason.Blank]: "There is no text to clip.",
  [FailureReason.Failed]: "The clip could not be saved.",
});

// Only this notification has a click action (handleNotificationClick).
const LOG_IN_HINT = " Click here to log in.";

/**
 * Says why a clip was not saved, without telling the user to click anything.
 * @param {FailureReason} reason
 */
export function describeFailureReason(reason) {
  return FAILURE_DESCRIPTIONS[reason];
}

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
    message: buildNotificationMessage(reason),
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

/** @param {FailureReason} reason */
function buildNotificationMessage(reason) {
  const description = describeFailureReason(reason);
  return reason === FailureReason.Unauthenticated ? description + LOG_IN_HINT : description;
}

/** @param {string} notificationId */
function isNotLoggedInNotification(notificationId) {
  return notificationId.startsWith(`clippy-${FailureReason.Unauthenticated}-`);
}
