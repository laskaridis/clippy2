// @vitest-environment jsdom
import { describe, expect, test, vi } from "vitest";
import { Clippings } from "../sidepanel/clippings.js";

const PAGE_URL = "https://example.com/article";
const EMPTY = "No clippings for this page yet.";
const UNREACHABLE = "Clippy could not be reached.";

/** A Clippy API whose answers to `listClippings` the test gives one by one, in any order. */
function buildApiStub() {
  const requests = [];
  const listClippings = vi.fn(() => new Promise((resolve) => requests.push(resolve)));
  return {
    listClippings,
    /** Answers the nth request and waits until the component has handled the answer. */
    async answer(n, result) {
      requests[n - 1](result);
      await new Promise((resolve) => setTimeout(resolve));
    },
  };
}

const listing = (...texts) => ({
  ok: true,
  clippings: texts.map((text, index) => ({ id: index + 1, text })),
  nextCursor: null,
});
const failure = (reason) => ({ ok: false, reason });

function showClippings(url = PAGE_URL) {
  const api = buildApiStub();
  const onLoggedOut = vi.fn();
  return { api, onLoggedOut, clippings: new Clippings({ api, url, onLoggedOut }) };
}

/** A component whose first request has been answered. */
async function showAnswered(result) {
  const shown = showClippings();
  await shown.api.answer(1, result);
  return shown;
}

const texts = ({ element }) => [...element.querySelectorAll("li p")].map((text) => text.textContent);
const buttons = ({ element }) => [...element.querySelectorAll("button")];

describe("showing a page's clippings", () => {
  test("asks once for the newest clippings of its page", () => {
    const { api } = showClippings();

    expect(api.listClippings).toHaveBeenCalledExactlyOnceWith({ url: PAGE_URL });
  });

  test("shows nothing while the clippings are being loaded", () => {
    const { clippings } = showClippings();

    expect(clippings.element.textContent).toBe("");
  });

  test("lists only the texts, in the order received, also when two are equal", async () => {
    const { clippings } = await showAnswered(listing("same", "other", "same"));

    expect(texts(clippings)).toEqual(["same", "other", "same"]);
    expect(clippings.element.textContent).toBe("sameothersame");
    expect(clippings.element.querySelector("a, button")).toBeNull();
  });

  test("says that a page has no clippings yet", async () => {
    const { clippings } = await showAnswered(listing());

    expect(clippings.element.textContent).toBe(EMPTY);
  });

  test("says that a page that cannot be clipped has no clippings yet, without a request", () => {
    const { clippings, api } = showClippings(null);
    clippings.refresh();

    expect(clippings.element.textContent).toBe(EMPTY);
    expect(api.listClippings).not.toHaveBeenCalled();
  });

  test.each(["unreachable", "failed"])("says that Clippy could not be reached when loading is %s", async (reason) => {
    const { clippings, onLoggedOut } = await showAnswered(failure(reason));

    expect(clippings.element.textContent).toBe(UNREACHABLE);
    expect(onLoggedOut).not.toHaveBeenCalled();
  });

  test("reports that the user is logged out and shows nothing itself", async () => {
    const { clippings, onLoggedOut } = await showAnswered(failure("unauthenticated"));

    expect(onLoggedOut).toHaveBeenCalledOnce();
    expect(clippings.element.textContent).toBe("");
  });
});

describe("long texts", () => {
  test.each([
    ["300 characters", "a".repeat(300)],
    ["300 emoji, which are 600 UTF-16 units", "😀".repeat(300)],
  ])("shows %s in full", async (_label, text) => {
    const { clippings } = await showAnswered(listing(text));

    expect(texts(clippings)).toEqual([text]);
    expect(buttons(clippings)).toEqual([]);
  });

  test.each([
    ["301 characters", "a".repeat(301), "a".repeat(300)],
    ["an emoji as its 300th character, which it keeps whole", `${"a".repeat(299)}😀b`, `${"a".repeat(299)}😀`],
    ["outer whitespace and line breaks, which count too", ` ${"a".repeat(298)}\nb`, ` ${"a".repeat(298)}\n`],
    ["markup across the cut", `${"a".repeat(295)}<img src=x>`, `${"a".repeat(295)}<img `],
  ])("cuts a text with %s, until Show more is clicked", async (_label, text, preview) => {
    const { clippings } = await showAnswered(listing(text));
    expect(texts(clippings)).toEqual([`${preview}…`]);
    expect(buttons(clippings).map((button) => button.textContent)).toEqual(["Show more"]);

    buttons(clippings)[0].click();

    expect(texts(clippings)).toEqual([text]);
    expect(buttons(clippings)).toEqual([]);
    expect(clippings.element.querySelector("img")).toBeNull();
  });

  test("Show more expands only its own clipping", async () => {
    const { clippings } = await showAnswered(listing("a".repeat(301), "b".repeat(301)));

    buttons(clippings)[1].click();

    expect(texts(clippings)).toEqual([`${"a".repeat(300)}…`, "b".repeat(301)]);
    expect(buttons(clippings)).toHaveLength(1);
  });
});

test("shows markup as literal text", async () => {
  const markup = ["<script>alert(1)</script>", "<img src=x onerror=alert(1)>", "&amp; <b>bold</b>"];

  const { clippings } = await showAnswered(listing(...markup));

  expect(texts(clippings)).toEqual(markup);
  expect(clippings.element.querySelector("script, img, b")).toBeNull();
});

describe("refreshing", () => {
  test("asks for the newest clippings again and leaves the list alone until they arrive", async () => {
    const { clippings, api } = await showAnswered(listing("first", "second"));

    clippings.refresh();

    expect(api.listClippings).toHaveBeenCalledTimes(2);
    expect(api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL });
    expect(texts(clippings)).toEqual(["first", "second"]);
  });

  test.each([
    { before: listing("first", "second"), answer: listing("new", "first"), shown: "newfirst" },
    { before: listing("first"), answer: listing(), shown: EMPTY },
    { before: listing("first"), answer: failure("unreachable"), shown: "first" },
    { before: listing("first"), answer: failure("failed"), shown: "first" },
    { before: listing(), answer: listing("new"), shown: "new" },
    { before: listing(), answer: failure("failed"), shown: UNREACHABLE },
    { before: failure("unreachable"), answer: listing("new"), shown: "new" },
    { before: failure("unreachable"), answer: listing(), shown: EMPTY },
  ])("shows $shown when $before is followed by $answer", async ({ before, answer, shown }) => {
    const { clippings, api } = await showAnswered(before);

    clippings.refresh();
    await api.answer(2, answer);

    expect(clippings.element.textContent).toBe(shown);
  });

  test("reports that the user was logged out meanwhile", async () => {
    const { clippings, api, onLoggedOut } = await showAnswered(listing("first"));

    clippings.refresh();
    await api.answer(2, failure("unauthenticated"));

    expect(onLoggedOut).toHaveBeenCalledOnce();
  });
});

describe("answers that overlap", () => {
  /** Two loads of the newest clippings, answered in the given order. */
  async function answerBoth(...answers) {
    const shown = showClippings();
    shown.clippings.refresh();
    for (const [n, result] of answers) await shown.api.answer(n, result);
    return shown;
  }

  test("shows each answer when they arrive in order, also while a later one is pending", async () => {
    const { clippings, api } = showClippings();
    clippings.refresh();
    clippings.refresh();

    await api.answer(1, listing("old"));
    expect(texts(clippings)).toEqual(["old"]);

    await api.answer(2, listing("new", "old"));
    expect(texts(clippings)).toEqual(["new", "old"]);
  });

  test.each([
    { label: "clippings", later: listing("new"), earlier: listing("old"), shown: "new" },
    { label: "a failure", later: listing("new"), earlier: failure("failed"), shown: "new" },
    { label: "a failure", later: listing(), earlier: failure("unreachable"), shown: EMPTY },
    { label: "a logout", later: listing("new"), earlier: failure("unauthenticated"), shown: "new" },
  ])("ignores $label arriving after a later load that shows $shown", async ({ later, earlier, shown }) => {
    const { clippings, onLoggedOut } = await answerBoth([2, later], [1, earlier]);

    expect(clippings.element.textContent).toBe(shown);
    expect(onLoggedOut).not.toHaveBeenCalled();
  });

  test("shows clippings that arrive after a later load failed", async () => {
    const { clippings } = await answerBoth([2, failure("failed")], [1, listing("old")]);

    expect(clippings.element.textContent).toBe("old");
  });

  test("shows nothing that arrives after a later load found the user logged out", async () => {
    const { clippings, onLoggedOut } = await answerBoth([2, failure("unauthenticated")], [1, listing("old")]);

    expect(clippings.element.textContent).toBe("");
    expect(onLoggedOut).toHaveBeenCalledOnce();
  });
});
