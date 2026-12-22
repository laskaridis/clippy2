import { isDeepStrictEqual } from "node:util";
import { describe, expect, test, vi } from "vitest";
import { FailureReason } from "../shared/api.js";
import { findLastClip, onLastClipChange, saveLastClip } from "../shared/last-clip.js";

const SAVED = { saved: true, url: "https://example.com/article" };
const TOO_LONG = { saved: false, reason: FailureReason.TooLong };
const UNREACHABLE = { saved: false, reason: FailureReason.Unreachable };

/** An in-memory stand-in for chrome.storage.session. Like Chrome, it reports no change when an equal value is set. */
function buildStorageArea() {
  const items = {};
  const listeners = [];
  return {
    items,
    get: async (key) => (key in items ? { [key]: items[key] } : {}),
    set: async (newItems) => {
      const changes = {};
      for (const [key, newValue] of Object.entries(newItems)) {
        if (!isDeepStrictEqual(items[key], newValue)) changes[key] = { oldValue: items[key], newValue };
        items[key] = newValue;
      }
      if (Object.keys(changes).length > 0) listeners.forEach((listener) => listener(changes));
    },
    onChanged: { addListener: (listener) => listeners.push(listener) },
  };
}

const withAnyId = (outcome) => ({ id: expect.any(String), ...outcome });

describe("last clip", () => {
  test("is not found before any clip", async () => {
    expect(await findLastClip(buildStorageArea())).toBeUndefined();
  });

  test.each([SAVED, ...Object.values(FailureReason).map((reason) => ({ saved: false, reason }))])(
    "is found later when it was %o",
    async (outcome) => {
      const storage = buildStorageArea();

      await saveLastClip(storage, outcome);

      expect(await findLastClip(storage)).toEqual(withAnyId(outcome));
    },
  );

  test.each([
    ["a saved clip replaces a failed one", TOO_LONG, SAVED],
    ["a failed clip replaces a saved one", SAVED, TOO_LONG],
    ["a failed clip replaces one that failed for another reason", TOO_LONG, UNREACHABLE],
  ])("is only the newest one: %s", async (_label, earlier, newest) => {
    const storage = buildStorageArea();

    await saveLastClip(storage, earlier);
    await saveLastClip(storage, newest);

    expect(await findLastClip(storage)).toStrictEqual(withAnyId(newest));
    expect(Object.keys(storage.items)).toHaveLength(1);
  });

  test.each([
    ["saved clips", SAVED],
    ["failures", TOO_LONG],
  ])("is reported twice for two identical %s in a row", async (_label, outcome) => {
    const storage = buildStorageArea();
    const listener = vi.fn();
    onLastClipChange(storage, listener);

    await saveLastClip(storage, outcome);
    await saveLastClip(storage, outcome);

    expect(listener.mock.calls).toEqual([[withAnyId(outcome)], [withAnyId(outcome)]]);
  });

  test("is reported to every listener, in order", async () => {
    const storage = buildStorageArea();
    const listeners = [vi.fn(), vi.fn()];
    listeners.forEach((listener) => onLastClipChange(storage, listener));

    await saveLastClip(storage, SAVED);
    await saveLastClip(storage, UNREACHABLE);

    for (const listener of listeners) {
      expect(listener.mock.calls).toEqual([[withAnyId(SAVED)], [withAnyId(UNREACHABLE)]]);
    }
  });

  test("is not reported when another item changes", async () => {
    const storage = buildStorageArea();
    const listener = vi.fn();
    onLastClipChange(storage, listener);

    await storage.set({ somethingElse: 1 });

    expect(listener).not.toHaveBeenCalled();
  });

  test("is not reported to a listener added after it", async () => {
    const storage = buildStorageArea();
    const listener = vi.fn();
    await saveLastClip(storage, TOO_LONG);

    onLastClipChange(storage, listener);
    expect(listener).not.toHaveBeenCalled();

    await saveLastClip(storage, SAVED);
    expect(listener).toHaveBeenCalledExactlyOnceWith(withAnyId(SAVED));
  });
});
