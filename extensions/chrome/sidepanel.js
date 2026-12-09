// @ts-check
// Side panel entry point: wires the page and Chrome APIs to lib/, where the logic lives.
import { LOGIN_URL } from "./config.js";
import { clearActiveTabBadge } from "./lib/badge.js";
import { findLastClipFailure, onLastClipFailureChange } from "./lib/last-failure.js";
import { describeFailureReason } from "./lib/notify.js";
import { checkSession, SessionState } from "./lib/session.js";

const main = /** @type {HTMLElement} */ (document.querySelector("main"));
const lastFailure = /** @type {HTMLElement} */ (document.querySelector("[role=alert]"));

// window.close() closes the side panel it runs in.
document.querySelector("#close")?.addEventListener("click", () => window.close());

async function showSessionState() {
  const state = await checkSession(fetch.bind(globalThis));
  main.replaceChildren(...buildContent(state));
}

/**
 * @param {SessionState} state
 * @returns {HTMLElement[]}
 */
function buildContent(state) {
  if (state === SessionState.LoggedOut) return [buildLogInButton()];
  if (state === SessionState.Unreachable) return [buildMessage("Clippy could not be reached.")];
  return [];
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

/** @param {import("./lib/notify.js").FailureReason | undefined} reason */
function showLastClipFailure(reason) {
  lastFailure.hidden = !reason;
  lastFailure.replaceChildren(
    ...(reason ? [buildMessage("Your last clip was not saved."), buildMessage(describeFailureReason(reason))] : []),
  );
}

// The user logs in or out in another tab, so check again whenever they come back to the panel.
window.addEventListener("focus", showSessionState);
showSessionState();

onLastClipFailureChange(chrome.storage.session, showLastClipFailure);
findLastClipFailure(chrome.storage.session).then(showLastClipFailure);

// The panel now tells the user about the failure, so the ! badge has done its job.
clearActiveTabBadge(chrome.tabs, chrome.action).catch(console.error);
