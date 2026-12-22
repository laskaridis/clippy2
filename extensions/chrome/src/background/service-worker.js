// @ts-check
// Service worker entry point: wires Chrome events to the modules that hold the logic.
import { createClippyApi } from "../shared/api.js";
import { clipSelection } from "./clip.js";
import { registerClipMenu } from "./menu.js";
import { handleNotificationClick } from "./notifications.js";

chrome.sidePanel.setPanelBehavior({ openPanelOnActionClick: true }).catch(console.error);

chrome.runtime.onInstalled.addListener(() => registerClipMenu(chrome.contextMenus));

// Registered synchronously at the top level so a click that wakes the service worker is not missed.
chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (!tab) return;
  const deps = {
    scripting: chrome.scripting,
    action: chrome.action,
    notifications: chrome.notifications,
    storage: chrome.storage.session,
    api: createClippyApi(fetch.bind(globalThis)),
  };
  return clipSelection(deps, info, tab);
});

// Registered at the top level too, so a notification click that wakes the service worker is not missed.
chrome.notifications.onClicked.addListener((notificationId) =>
  handleNotificationClick({ notifications: chrome.notifications, tabs: chrome.tabs }, notificationId),
);
