// @ts-check
import { LOGIN_URL } from "../config.js";
import { FailureReason } from "../shared/api.js";
import { describeFailureReason } from "../shared/failure-messages.js";

// Only this notification has a click action (handleNotificationClick).
const LOG_IN_HINT = " Click here to log in.";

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
    // From the root, because Chrome resolves a relative path against the service worker's folder.
    iconUrl: "/icons/icon-128.png",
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
