// @ts-check
// How the last clip went is shared with the side panel, so the user learns about a failure even when notifications are
// blocked. Session storage keeps it until the browser closes.

/** @typedef {import("./api.js").FailureReason} FailureReason */
/** @typedef {Pick<chrome.storage.StorageArea, "get" | "set" | "onChanged">} StorageArea */
/** @typedef {{ saved: true, url: string | undefined } | { saved: false, reason: FailureReason }} LastClipOutcome */
/** @typedef {{ id: string } & LastClipOutcome} LastClip */

const LAST_CLIP_KEY = "lastClip";

/**
 * Replaces the previous outcome.
 * @param {Pick<StorageArea, "set">} storage
 * @param {LastClipOutcome} outcome
 */
export function saveLastClip(storage, outcome) {
  // Chrome reports no change when an equal value is set, so the id makes two identical clips in a row differ.
  return storage.set({ [LAST_CLIP_KEY]: { id: crypto.randomUUID(), ...outcome } });
}

/**
 * @param {Pick<StorageArea, "get">} storage
 * @returns {Promise<LastClip | undefined>}
 */
export async function findLastClip(storage) {
  const items = await storage.get(LAST_CLIP_KEY);
  // Only saveLastClip writes this key, so its value is a LastClip.
  return /** @type {LastClip | undefined} */ (items[LAST_CLIP_KEY]);
}

/**
 * Calls `listener` with the last clip each time one is recorded.
 * @param {Pick<StorageArea, "onChanged">} storage
 * @param {(lastClip: LastClip) => void} listener
 */
export function onLastClipChange(storage, listener) {
  storage.onChanged.addListener((changes) => {
    // Nothing removes the item, so a change always has a new value.
    if (LAST_CLIP_KEY in changes) listener(/** @type {LastClip} */ (changes[LAST_CLIP_KEY].newValue));
  });
}
