// @ts-check
// The last clip failure is shared with the side panel, so the user learns about it even when notifications are
// blocked. Session storage keeps it until the browser closes.

/** @typedef {import("./notify.js").FailureReason} FailureReason */
/** @typedef {Pick<chrome.storage.StorageArea, "get" | "set" | "remove" | "onChanged">} StorageArea */

export const LAST_CLIP_FAILURE_KEY = "lastClipFailure";

/**
 * @param {Pick<StorageArea, "set">} storage
 * @param {FailureReason} reason
 */
export function saveLastClipFailure(storage, reason) {
  return storage.set({ [LAST_CLIP_FAILURE_KEY]: reason });
}

/** @param {Pick<StorageArea, "remove">} storage */
export function forgetLastClipFailure(storage) {
  return storage.remove(LAST_CLIP_FAILURE_KEY);
}

/**
 * @param {Pick<StorageArea, "get">} storage
 * @returns {Promise<FailureReason | undefined>}
 */
export async function findLastClipFailure(storage) {
  const items = await storage.get(LAST_CLIP_FAILURE_KEY);
  // Only saveLastClipFailure writes this key, so its value is a FailureReason.
  return /** @type {FailureReason | undefined} */ (items[LAST_CLIP_FAILURE_KEY]);
}

/**
 * Calls `listener` with the new last clip failure, or undefined once it is forgotten.
 * @param {Pick<StorageArea, "onChanged">} storage
 * @param {(reason: FailureReason | undefined) => void} listener
 */
export function onLastClipFailureChange(storage, listener) {
  storage.onChanged.addListener((changes) => {
    if (LAST_CLIP_FAILURE_KEY in changes) {
      listener(/** @type {FailureReason | undefined} */ (changes[LAST_CLIP_FAILURE_KEY].newValue));
    }
  });
}
