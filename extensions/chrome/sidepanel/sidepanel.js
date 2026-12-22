// @ts-check
// Side panel entry point: the container for the current page's clippings. It owns the login, which page is current and
// why the last clip was not saved.
import { LOGIN_URL } from "../config.js";
import { createClippyApi, FailureReason } from "../shared/api.js";
import { clearActiveTabBadge } from "../shared/badge.js";
import { describeFailureReason } from "../shared/failure-messages.js";
import { findLastClip, onLastClipChange } from "../shared/last-clip.js";
import { Clippings } from "./clippings.js";
import { buildMessage, buildUnreachableMessage } from "./messages.js";

const api = createClippyApi(fetch.bind(globalThis));
const main = /** @type {HTMLElement} */ (document.querySelector("main"));
const lastFailure = /** @type {HTMLElement} */ (document.querySelector("[role=alert]"));

// window.close() closes the side panel it runs in.
document.querySelector("#close")?.addEventListener("click", () => window.close());

/**
 * What the side panel knows about the login. It is `Unknown` until a check is answered, and after one that failed.
 * @enum {string}
 */
const Login = Object.freeze({ Unknown: "unknown", LoggedIn: "logged_in", LoggedOut: "logged_out" });

/** @type {Login} */
let login = Login.Unknown;
/**
 * The current page's URL without its fragment, or null when it cannot be clipped. Undefined until it is first read.
 * @type {string | null | undefined}
 */
let page;
/**
 * The current page's clippings, exactly while logged in.
 * @type {Clippings | undefined}
 */
let clippings;

// Only the latest of each counts, so an answer that arrives late changes nothing.
/** @type {symbol | undefined} */
let latestTabRead;
/** @type {symbol | undefined} */
let pendingLoginCheck;

async function followActiveTab() {
  const tabRead = (latestTabRead = Symbol("tab read"));
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  if (tabRead !== latestTabRead) return;

  const activePage = findPage(tab?.url);
  if (activePage === page) return;
  page = activePage;

  // No page URL is sent before the user is known to be logged in, nor while "Log in" is shown.
  if (login === Login.LoggedIn) showClippings();
  if (login === Login.Unknown && !pendingLoginCheck) checkLogin();
}

/** @param {string | undefined} url */
function findPage(url) {
  return url && /^https?:/.test(url) ? url.split("#")[0] : null;
}

/** The user may have logged in or out in another tab, or changed the clippings, so ask again on return. */
function refresh() {
  // The first page is still being read, and showing it checks the login.
  if (page === undefined) return;

  if (clippings && page !== null) clippings.refresh();
  else checkLogin();
}

async function checkLogin() {
  const loginCheck = (pendingLoginCheck = Symbol("login check"));
  const session = await api.checkSession();
  if (loginCheck !== pendingLoginCheck) return;

  pendingLoginCheck = undefined;
  if (session.ok) showClippings();
  else if (session.reason === FailureReason.Unauthenticated) showLogIn();
  else showUnreachable();
}

/** Starts anew for the current page, which must have been read. */
function showClippings() {
  const shown = new Clippings({
    api,
    url: /** @type {string | null} */ (page),
    // The clippings of an earlier page may still find out late, when it no longer matters.
    onLoggedOut: () => {
      if (clippings === shown) showLogIn();
    },
  });
  // The clippings now tell whether the user is logged in, so an earlier check no longer matters.
  pendingLoginCheck = undefined;
  login = Login.LoggedIn;
  clippings = shown;
  main.replaceChildren(shown.element);
}

function showLogIn() {
  login = Login.LoggedOut;
  clippings = undefined;
  main.replaceChildren(buildLogInButton());
}

/** A failed check tells nothing about the login, so the next page change or return to the panel checks it again. */
function showUnreachable() {
  login = Login.Unknown;
  clippings = undefined;
  main.replaceChildren(buildUnreachableMessage());
}

function buildLogInButton() {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "Log in";
  button.addEventListener("click", () => chrome.tabs.create({ url: LOGIN_URL }));
  return button;
}

/** @param {import("../shared/last-clip.js").LastClip} lastClip */
function showNewClip(lastClip) {
  showLastClipFailure(lastClip);
  if (!lastClip.saved || !page || findPage(lastClip.url) !== page) return;

  if (clippings) clippings.refresh();
  // The clip was saved, so the user must be logged in.
  else showClippings();
}

/** @param {import("../shared/last-clip.js").LastClip | undefined} lastClip */
function showLastClipFailure(lastClip) {
  const reason = lastClip && !lastClip.saved ? lastClip.reason : undefined;
  lastFailure.hidden = !reason;
  lastFailure.replaceChildren(
    ...(reason ? [buildMessage("Your last clip was not saved."), buildMessage(describeFailureReason(reason))] : []),
  );
}

window.addEventListener("focus", refresh);
// Reading the active tab again on every event also covers closed tabs and events of other windows.
chrome.tabs.onActivated.addListener(followActiveTab);
chrome.tabs.onUpdated.addListener(followActiveTab);
followActiveTab();

onLastClipChange(chrome.storage.session, showNewClip);
findLastClip(chrome.storage.session).then(showLastClipFailure);

// The panel now tells the user about the failure, so the ! badge has done its job.
clearActiveTabBadge(chrome.tabs, chrome.action).catch(console.error);
