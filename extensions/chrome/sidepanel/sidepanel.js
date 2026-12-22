// @ts-check
// Side panel entry point: shows the login state and why the last clip was not saved.
import { LOGIN_URL } from "../config.js";
import { createClippyApi, FailureReason } from "../shared/api.js";
import { clearActiveTabBadge } from "../shared/badge.js";
import { describeFailureReason } from "../shared/failure-messages.js";
import { findLastClip, onLastClipChange } from "../shared/last-clip.js";

const api = createClippyApi(fetch.bind(globalThis));
const main = /** @type {HTMLElement} */ (document.querySelector("main"));
const lastFailure = /** @type {HTMLElement} */ (document.querySelector("[role=alert]"));

// window.close() closes the side panel it runs in.
document.querySelector("#close")?.addEventListener("click", () => window.close());

async function showSessionState() {
  const session = await api.checkSession();
  main.replaceChildren(...buildContent(session));
}

/**
 * @param {import("../shared/api.js").ApiResult} session
 * @returns {HTMLElement[]}
 */
function buildContent(session) {
  if (session.ok) return [];
  if (session.reason === FailureReason.Unauthenticated) return [buildLogInButton()];
  // Any other answer tells nothing about the login, so to the user it is the same as no answer.
  return [buildMessage("Clippy could not be reached.")];
}

function buildLogInButton() {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "Log in";
  button.addEventListener("click", () => chrome.tabs.create({ url: LOGIN_URL }));
  return button;
}

/** @param {string} text */
function buildMessage(text) {
  const message = document.createElement("p");
  message.textContent = text;
  return message;
}

/** @param {import("../shared/last-clip.js").LastClip | undefined} lastClip */
function showLastClipFailure(lastClip) {
  const reason = lastClip && !lastClip.saved ? lastClip.reason : undefined;
  lastFailure.hidden = !reason;
  lastFailure.replaceChildren(
    ...(reason ? [buildMessage("Your last clip was not saved."), buildMessage(describeFailureReason(reason))] : []),
  );
}

// The user logs in or out in another tab, so check again whenever they come back to the panel.
window.addEventListener("focus", showSessionState);
showSessionState();

onLastClipChange(chrome.storage.session, showLastClipFailure);
findLastClip(chrome.storage.session).then(showLastClipFailure);

// The panel now tells the user about the failure, so the ! badge has done its job.
clearActiveTabBadge(chrome.tabs, chrome.action).catch(console.error);
