import { describe, expect, test, vi } from "vitest";
import { FailureReason } from "../lib/notify.js";
import {
  findLastClipFailure,
  forgetLastClipFailure,
  onLastClipFailureChange,
  saveLastClipFailure,
} from "../lib/last-failure.js";

/** An in-memory stand-in for chrome.storage.session. */
function buildStorageArea() {
  const items = {};
  const listeners = [];
  const notify = (changes) => listeners.forEach((listener) => listener(changes));
  return {
    get: vi.fn(async (key) => (key in items ? { [key]: items[key] } : {})),
    set: vi.fn(async (newItems) => {
      const changes = {};
      for (const [key, newValue] of Object.entries(newItems)) {
        changes[key] = { oldValue: items[key], newValue };
        items[key] = newValue;
      }
      notify(changes);
    }),
    remove: vi.fn(async (key) => {
      if (!(key in items)) return;
      const changes = { [key]: { oldValue: items[key] } };
      delete items[key];
      notify(changes);
    }),
    onChanged: { addListener: (listener) => listeners.push(listener) },
  };
}

describe("last clip failure", () => {
  test("is found after it is saved", async () => {
    const storage = buildStorageArea();

    await saveLastClipFailure(storage, FailureReason.TooLong);

    expect(await findLastClipFailure(storage)).toBe(FailureReason.TooLong);
  });

  test("is not found before any failure or after it is forgotten", async () => {
    const storage = buildStorageArea();
    expect(await findLastClipFailure(storage)).toBeUndefined();

    await saveLastClipFailure(storage, FailureReason.Blank);
    await forgetLastClipFailure(storage);

    expect(await findLastClipFailure(storage)).toBeUndefined();
  });

  test("reports each change to listeners, undefined when forgotten", async () => {
    const storage = buildStorageArea();
    const listener = vi.fn();
    onLastClipFailureChange(storage, listener);

    await saveLastClipFailure(storage, FailureReason.Unreachable);
    await forgetLastClipFailure(storage);

    expect(listener.mock.calls).toEqual([[FailureReason.Unreachable], [undefined]]);
  });

  test("ignores changes to other items", async () => {
    const storage = buildStorageArea();
    const listener = vi.fn();
    onLastClipFailureChange(storage, listener);

    await storage.set({ somethingElse: 1 });

    expect(listener).not.toHaveBeenCalled();
  });
});
