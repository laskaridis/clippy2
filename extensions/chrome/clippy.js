// @ts-check
// Service worker entry point: wires Chrome events to lib/, where the logic lives.
import { clipSelection } from "./lib/clip.js";
import { registerClipMenu } from "./lib/menu.js";

chrome.runtime.onInstalled.addListener(() => registerClipMenu(chrome.contextMenus));

// Registered synchronously at the top level so a click that wakes the service worker is not missed.
chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (!tab) return;
  const deps = { scripting: chrome.scripting, action: chrome.action, fetch: fetch.bind(globalThis) };
  return clipSelection(deps, info, tab);
});
