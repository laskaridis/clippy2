// @vitest-environment jsdom
import { describe, expect, test, vi } from "vitest";
import { Clippings } from "./clippings.js";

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

let lastId = 0;
const buildClipping = (text) => ({ id: ++lastId, text, labels: [] });
/** An answer whose oldest clipping is the page's oldest. */
const listing = (...texts) => ({ ok: true, clippings: texts.map(buildClipping), nextCursor: null });
/** An answer with clippings older than its own still to load, after `nextCursor`. */
const listingBefore = (nextCursor, ...texts) => ({ ...listing(...texts), nextCursor });
/** The same answer, except that its nth clipping has the nth of `labels`, and the ones after those have none. */
const withLabels = (answer, ...labels) => ({
  ...answer,
  clippings: answer.clippings.map((clipping, index) => ({ ...clipping, labels: labels[index] ?? [] })),
});
const failure = (reason) => ({ ok: false, reason });
/** The same answer received again, as a new object. */
const repeat = (answer) => structuredClone(answer);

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
const findLabelList = (item) => item.querySelector('ul[aria-label="Labels"]');
/** The labels of each listed clipping, or null for one without a list of labels. */
const labels = ({ element }) =>
  [...element.querySelectorAll(":scope > ul > li")].map((item) => {
    const list = findLabelList(item);
    return list && [...list.children].map((label) => label.textContent);
  });
const buttons = ({ element }) => [...element.querySelectorAll("button")];
const findButton = (clippings, label) => buttons(clippings).find((button) => button.textContent === label);
const clickLoadMore = (clippings) => findButton(clippings, "Load more").click();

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

describe("labels", () => {
  const LONG_TEXT = "a".repeat(301);
  const CUT_TEXT = `${"a".repeat(300)}…`;

  test("are listed below their clipping's text, in the order received", async () => {
    const { clippings } = await showAnswered(withLabels(listing("first", "second"), ["b", "a"], ["c"]));

    expect(labels(clippings)).toEqual([["b", "a"], ["c"]]);
    expect(clippings.element.textContent).toBe("firstbasecondc");
  });

  test("leave nothing behind for a clipping without any", async () => {
    const { clippings } = await showAnswered(withLabels(listing("first", "second"), ["a"], []));

    expect(labels(clippings)).toEqual([["a"], null]);
    expect(clippings.element.querySelector(":scope > ul").lastChild.children).toHaveLength(1);
  });

  test("stay below the text after Show more", async () => {
    const { clippings } = await showAnswered(withLabels(listing(LONG_TEXT), ["b", "a"]));
    expect(clippings.element.textContent).toBe(`${CUT_TEXT}Show moreba`);

    findButton(clippings, "Show more").click();

    expect(clippings.element.textContent).toBe(`${LONG_TEXT}ba`);
    expect(labels(clippings)).toEqual([["b", "a"]]);
  });

  test("are shown for clippings added by Load more too", async () => {
    const { clippings, api } = await showAnswered(withLabels(listingBefore("cursor", "first"), ["a"]));

    clickLoadMore(clippings);
    await api.answer(2, withLabels(listing(LONG_TEXT, "last"), ["c", "b"]));
    expect(labels(clippings)).toEqual([["a"], ["c", "b"], null]);

    findButton(clippings, "Show more").click();
    expect(clippings.element.textContent).toBe(`firsta${LONG_TEXT}cblast`);
    expect(labels(clippings)).toEqual([["a"], ["c", "b"], null]);
  });

  test("are plain text that does nothing when clicked", async () => {
    const { clippings, api } = await showAnswered(withLabels(listing("first"), ["a"]));
    const list = findLabelList(clippings.element);
    const before = clippings.element.innerHTML;

    list.firstChild.click();

    expect(list.querySelector("a, button, input, [tabindex]")).toBeNull();
    expect(clippings.element.innerHTML).toBe(before);
    expect(api.listClippings).toHaveBeenCalledOnce();
  });

  test("show markup literally", async () => {
    const markup = ["<script>alert(1)</script>", "<img src=x onerror=alert(1)>", "&amp; <b>bold</b>"];

    const { clippings } = await showAnswered(withLabels(listing("first"), markup));

    expect(labels(clippings)).toEqual([markup]);
    expect(clippings.element.querySelector("script, img, b")).toBeNull();
  });
});

describe("loading older clippings", () => {
  test("offers Load more once, below the list, when older clippings exist", async () => {
    const { clippings } = await showAnswered(listingBefore("cursor", "first", "second"));

    expect(clippings.element.textContent).toBe("firstsecondLoad more");
    expect(findButton(clippings, "Load more").closest("li")).toBeNull();
  });

  test.each([
    ["20 clippings without older ones", listing(...Array.from({ length: 20 }, (_, index) => `text ${index}`)), 20],
    ["no clippings", listing(), 0],
    ["a failure", failure("failed"), 0],
  ])("does not offer Load more for %s", async (_label, answer, listed) => {
    const { clippings } = await showAnswered(answer);

    expect(texts(clippings)).toHaveLength(listed);
    expect(buttons(clippings)).toEqual([]);
  });

  test("adds the clippings after the last answer's cursor below the list, until there are no older ones", async () => {
    const { clippings, api } = await showAnswered(listingBefore("a+b/c==--9", "5", "4"));

    clickLoadMore(clippings);
    await api.answer(2, listingBefore("d&e%20=--8", "3", "2"));
    expect(clippings.element.textContent).toBe("5432Load more");

    clickLoadMore(clippings);
    await api.answer(3, listing("1"));
    expect(clippings.element.textContent).toBe("54321");
    expect(api.listClippings.mock.calls).toEqual([
      [{ url: PAGE_URL }],
      [{ url: PAGE_URL, cursor: "a+b/c==--9" }],
      [{ url: PAGE_URL, cursor: "d&e%20=--8" }],
    ]);
  });

  test("leaves the list alone until the older clippings arrive", async () => {
    const { clippings } = await showAnswered(listingBefore("cursor", "first", "second"));

    clickLoadMore(clippings);

    expect(texts(clippings)).toEqual(["first", "second"]);
  });

  test("only takes Load more away when the older clippings were deleted meanwhile", async () => {
    const { clippings, api } = await showAnswered(listingBefore("cursor", "first"));

    clickLoadMore(clippings);
    await api.answer(2, listing());

    expect(clippings.element.textContent).toBe("first");
  });

  test("cuts long texts and shows markup literally in added clippings too", async () => {
    const markup = "<img src=x onerror=alert(1)>";
    const { clippings, api } = await showAnswered(listingBefore("cursor", "first"));

    clickLoadMore(clippings);
    await api.answer(2, listing("a".repeat(301), markup));
    expect(texts(clippings)).toEqual(["first", `${"a".repeat(300)}…`, markup]);
    expect(clippings.element.querySelector("img")).toBeNull();

    findButton(clippings, "Show more").click();
    expect(texts(clippings)).toEqual(["first", "a".repeat(301), markup]);
  });

  test("keeps texts expanded that were expanded before the click or while the answer is pending", async () => {
    const [before, meanwhile, never] = ["a", "b", "c"].map((letter) => letter.repeat(301));
    const { clippings, api } = await showAnswered(listingBefore("cursor", before, meanwhile, never));

    findButton(clippings, "Show more").click();
    clickLoadMore(clippings);
    findButton(clippings, "Show more").click();
    await api.answer(2, listing("older"));

    expect(texts(clippings)).toEqual([before, meanwhile, `${"c".repeat(300)}…`, "older"]);
  });

  test("loads once when clicked twice before the answer, and can load more after it", async () => {
    const { clippings, api } = await showAnswered(listingBefore("first cursor", "3"));

    clickLoadMore(clippings);
    clickLoadMore(clippings);
    expect(api.listClippings).toHaveBeenCalledTimes(2);
    await api.answer(2, listingBefore("second cursor", "2"));
    expect(texts(clippings)).toEqual(["3", "2"]);

    clickLoadMore(clippings);
    expect(api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL, cursor: "second cursor" });
    await api.answer(3, listing("1"));
    expect(texts(clippings)).toEqual(["3", "2", "1"]);
  });

  test.each(["failed", "unreachable"])(
    "keeps the list and says once, next to the button, that loading was %s, also when a retry is",
    async (reason) => {
      const { clippings, api, onLoggedOut } = await showAnswered(listingBefore("cursor", "first"));

      for (const request of [2, 3]) {
        clickLoadMore(clippings);
        await api.answer(request, failure(reason));

        expect(clippings.element.textContent).toBe(`firstLoad more${UNREACHABLE}`);
        expect(texts(clippings)).toEqual(["first"]);
      }
      expect(onLoggedOut).not.toHaveBeenCalled();
    },
  );

  test.each([
    { answer: listing("older"), shown: "firstolder" },
    { answer: listingBefore("next cursor", "older"), shown: "firstolderLoad more" },
  ])("a retry asks for the same clippings and removes the message, showing $shown", async ({ answer, shown }) => {
    const { clippings, api } = await showAnswered(listingBefore("cursor", "first"));
    clickLoadMore(clippings);
    await api.answer(2, failure("failed"));

    clickLoadMore(clippings);
    expect(api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL, cursor: "cursor" });
    await api.answer(3, answer);

    expect(clippings.element.textContent).toBe(shown);
  });

  test("keeps the keyboard focus on the button while it stays", async () => {
    const { clippings, api } = await showAnswered(listingBefore("cursor", "3"));
    document.body.append(clippings.element);
    const loadMore = findButton(clippings, "Load more");
    loadMore.focus();

    for (const [request, answer] of [
      [2, failure("failed")],
      [3, listingBefore("next cursor", "2")],
    ]) {
      loadMore.click();
      expect(document.activeElement).toBe(loadMore);
      await api.answer(request, answer);
      expect(document.activeElement).toBe(loadMore);
    }
    clippings.element.remove();
  });

  test("reports that the user was logged out meanwhile, without a message", async () => {
    const { clippings, api, onLoggedOut } = await showAnswered(listingBefore("cursor", "first"));

    clickLoadMore(clippings);
    await api.answer(2, failure("unauthenticated"));

    expect(onLoggedOut).toHaveBeenCalledOnce();
    expect(clippings.element.textContent).not.toContain(UNREACHABLE);
  });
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

  test("says that a refresh failed once the last listed clipping is gone", async () => {
    const { clippings, api } = await showAnswered(listing("first"));
    clippings.refresh();
    await api.answer(2, listing());

    clippings.refresh();
    await api.answer(3, failure("failed"));

    expect(clippings.element.textContent).toBe(UNREACHABLE);
  });

  test("reports that the user was logged out meanwhile", async () => {
    const { clippings, api, onLoggedOut } = await showAnswered(listing("first"));

    clippings.refresh();
    await api.answer(2, failure("unauthenticated"));

    expect(onLoggedOut).toHaveBeenCalledOnce();
  });
});

describe("refreshing a list the user has worked with", () => {
  const LONG_TEXT = "a".repeat(301);
  const CUT_TEXT = `${"a".repeat(300)}…`;

  /**
   * An expanded text and an older clipping added by "Load more". Refreshes start with request 3. The labels are those
   * of the newest clippings.
   */
  async function showWorkedWith(...labels) {
    const newest = withLabels(listingBefore("cursor", LONG_TEXT, "second"), ...labels);
    const shown = await showAnswered(newest);
    findButton(shown.clippings, "Show more").click();
    clickLoadMore(shown.clippings);
    await shown.api.answer(2, withLabels(listingBefore("older cursor", "older"), ["Old"]));
    return { ...shown, newest };
  }

  test.each([
    { label: "nothing changed", failures: [], request: 4 },
    { label: "it fails", failures: ["unreachable", "failed"], request: 6 },
  ])("keeps the list and where Load more continues when $label", async ({ failures, request }) => {
    const { clippings, api, newest } = await showWorkedWith(["Ruby", "Work"], ["Ideas"]);
    const answers = [...failures.map(failure), repeat(newest)];

    for (const [index, answer] of answers.entries()) {
      clippings.refresh();
      await api.answer(3 + index, answer);
      expect(clippings.element.textContent).toBe(`${LONG_TEXT}RubyWorksecondIdeasolderOldLoad more`);
    }

    clickLoadMore(clippings);
    expect(api.listClippings).toHaveBeenCalledTimes(request);
    expect(api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL, cursor: "older cursor" });
  });

  test.each([
    {
      label: "a clipping was added",
      change: ({ clippings }) => listingBefore("new cursor", "new", ...clippings.map(({ text }) => text)),
      shown: `new${CUT_TEXT}Show moresecondLoad more`,
    },
    {
      label: "a text was deleted and clipped again",
      change: () => listingBefore("cursor", LONG_TEXT, "second"),
      shown: `${CUT_TEXT}Show moresecondLoad more`,
    },
    {
      label: "the older clippings were deleted",
      change: (newest) => ({ ...repeat(newest), nextCursor: null }),
      shown: `${CUT_TEXT}Show moresecond`,
    },
    {
      label: "the last of the newest clippings was deleted",
      change: ({ clippings, ...rest }) => ({ ...rest, clippings: clippings.slice(0, 1) }),
      shown: `${CUT_TEXT}Show moreLoad more`,
    },
  ])("starts again from the newest clippings when $label", async ({ change, shown }) => {
    const { clippings, api, newest } = await showWorkedWith();

    clippings.refresh();
    await api.answer(3, change(newest));

    expect(clippings.element.textContent).toBe(shown);
  });

  test.each([
    { label: "added to a clipping without any", before: [[], []], after: [[], ["Ruby"]] },
    { label: "added to a clipping with one", before: [[], ["Ruby"]], after: [[], ["Ruby", "Work"]] },
    { label: "one of two removed", before: [[], ["Ruby", "Work"]], after: [[], ["Work"]] },
    { label: "the only one removed", before: [[], ["Ruby"]], after: [[], []] },
    { label: "replaced by another", before: [[], ["Ruby"]], after: [[], ["Work"]] },
    { label: "written again in lower case", before: [[], ["Ruby"]], after: [[], ["ruby"]] },
    { label: "moved to another clipping", before: [["Ruby"], []], after: [[], ["Ruby"]] },
    { label: "two replaced by one with a comma", before: [[], ["a", "b"]], after: [[], ["a,b"]] },
  ])("starts again from the newest clippings when labels changed: $label", async ({ before, after }) => {
    const { clippings, api, newest } = await showWorkedWith(...before);

    clippings.refresh();
    await api.answer(3, withLabels(newest, ...after));

    expect(texts(clippings)).toEqual([CUT_TEXT, "second"]);
    expect(labels(clippings)).toEqual(after.map((names) => (names.length === 0 ? null : names)));
    clickLoadMore(clippings);
    expect(api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL, cursor: "cursor" });
  });

  test("keeps the message of a failed Load more when nothing changed", async () => {
    const newest = listingBefore("cursor", "first");
    const { clippings, api } = await showAnswered(newest);
    clickLoadMore(clippings);
    await api.answer(2, failure("failed"));

    clippings.refresh();
    await api.answer(3, repeat(newest));

    expect(clippings.element.textContent).toBe(`firstLoad more${UNREACHABLE}`);
  });

  test.each(["before", "after"])("Show more works when clicked %s an unchanged answer arrives", async (moment) => {
    const newest = listing(LONG_TEXT);
    const { clippings, api } = await showAnswered(newest);
    const showMore = findButton(clippings, "Show more");

    clippings.refresh();
    if (moment === "before") showMore.click();
    await api.answer(2, repeat(newest));
    if (moment === "after") showMore.click();

    expect(clippings.element.textContent).toBe(LONG_TEXT);
  });

  test("keeps a text expanded between the answers to the first load and an overlapping refresh", async () => {
    const newest = listing(LONG_TEXT);
    const { clippings, api } = showClippings();
    clippings.refresh();
    await api.answer(1, newest);
    findButton(clippings, "Show more").click();

    await api.answer(2, repeat(newest));

    expect(clippings.element.textContent).toBe(LONG_TEXT);
  });

  test("says again that there are no clippings once a refresh succeeds after one that failed", async () => {
    const { clippings, api } = await showAnswered(listing());
    clippings.refresh();
    await api.answer(2, failure("unreachable"));

    clippings.refresh();
    await api.answer(3, listing());

    expect(clippings.element.textContent).toBe(EMPTY);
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

describe("loading older clippings while refreshing", () => {
  const refresh = (clippings) => clippings.refresh();

  /** A listed page with requests 2 and 3 pending, sent by `first` and `second`. */
  async function showLoading(first, second) {
    const newest = listingBefore("old cursor", "old");
    const shown = await showAnswered(newest);
    first(shown.clippings);
    second(shown.clippings);
    return { ...shown, newest };
  }

  describe.each([
    { order: "before", acts: [clickLoadMore, refresh], older: 2, refreshed: 3 },
    { order: "after", acts: [refresh, clickLoadMore], older: 3, refreshed: 2 },
  ])("with Load more clicked $order the refresh", ({ acts, older, refreshed }) => {
    test.each([
      ["clippings", listing("older")],
      ["a failure", failure("failed")],
      ["a logout", failure("unauthenticated")],
    ])("ignores %s for a list that was replaced", async (_label, answer) => {
      const { clippings, api, onLoggedOut } = await showLoading(...acts);

      await api.answer(refreshed, listingBefore("new cursor", "new"));
      await api.answer(older, answer);

      expect(clippings.element.textContent).toBe("newLoad more");
      expect(onLoggedOut).not.toHaveBeenCalled();
    });

    test("can load more of the new list while the old answer is pending, which disturbs nothing", async () => {
      const { clippings, api } = await showLoading(...acts);
      await api.answer(refreshed, listingBefore("new cursor", "new"));

      clickLoadMore(clippings);
      expect(api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL, cursor: "new cursor" });
      await api.answer(older, listing("older than old"));
      clickLoadMore(clippings);
      expect(api.listClippings).toHaveBeenCalledTimes(4);
      expect(clippings.element.textContent).toBe("newLoad more");

      await api.answer(4, listing("older than new"));
      expect(clippings.element.textContent).toBe("newolder than new");
    });

    test.each([
      ["clippings were added", listing("older")],
      ["Load more failed", failure("failed")],
    ])("still shows refreshed clippings that arrive after %s", async (_label, answer) => {
      const { clippings, api } = await showLoading(...acts);

      await api.answer(older, answer);
      await api.answer(refreshed, listingBefore("new cursor", "new"));

      expect(clippings.element.textContent).toBe("newLoad more");
    });

    test("still reports a logout found by the refresh after older clippings were added", async () => {
      const { api, onLoggedOut } = await showLoading(...acts);

      await api.answer(older, listing("older"));
      await api.answer(refreshed, failure("unauthenticated"));

      expect(onLoggedOut).toHaveBeenCalledOnce();
    });

    test.each([
      ["before", (answers) => answers],
      ["after", (answers) => answers.toReversed()],
    ])("adds older clippings once when the refresh fails %s they arrive", async (_label, order) => {
      const { clippings, api } = await showLoading(...acts);

      for (const [request, answer] of order([
        [refreshed, failure("unreachable")],
        [older, listing("older")],
      ])) {
        await api.answer(request, answer);
      }

      expect(clippings.element.textContent).toBe("oldolder");
    });

    describe.each(["before", "after"])("and an unchanged refresh answered %s it", (moment) => {
      async function answerBoth({ api, newest }, olderAnswer) {
        if (moment === "before") await api.answer(refreshed, repeat(newest));
        await api.answer(older, olderAnswer);
        if (moment === "after") await api.answer(refreshed, repeat(newest));
      }

      test("adds the older clippings once, and continues after them", async () => {
        const shown = await showLoading(...acts);

        await answerBoth(shown, listingBefore("older cursor", "older"));
        expect(shown.clippings.element.textContent).toBe("oldolderLoad more");

        clickLoadMore(shown.clippings);
        expect(shown.api.listClippings).toHaveBeenLastCalledWith({ url: PAGE_URL, cursor: "older cursor" });
      });

      test("says once that Load more failed", async () => {
        const shown = await showLoading(...acts);

        await answerBoth(shown, failure("failed"));

        expect(shown.clippings.element.textContent).toBe(`oldLoad more${UNREACHABLE}`);
      });
    });
  });

  test("shows no refreshed clippings after a later Load more found the user logged out", async () => {
    const { clippings, api, onLoggedOut } = await showLoading(refresh, clickLoadMore);

    await api.answer(3, failure("unauthenticated"));
    await api.answer(2, listing("new"));

    expect(texts(clippings)).toEqual(["old"]);
    expect(onLoggedOut).toHaveBeenCalledOnce();
  });

  test.each([
    ["clippings", listing("older")],
    ["a failure", failure("failed")],
    ["a logout", failure("unauthenticated")],
  ])("ignores %s from Load more after a later refresh found the user logged out", async (_label, answer) => {
    const { clippings, api, onLoggedOut } = await showLoading(clickLoadMore, refresh);

    await api.answer(3, failure("unauthenticated"));
    await api.answer(2, answer);

    expect(clippings.element.textContent).toBe("oldLoad more");
    expect(onLoggedOut).toHaveBeenCalledOnce();
  });

  test.each([
    { before: listingBefore("cursor", "old"), answer: listing("new"), shown: "new" },
    { before: listing("old"), answer: listingBefore("cursor", "new"), shown: "newLoad more" },
  ])("a refresh decides anew whether older clippings exist, showing $shown", async ({ before, answer, shown }) => {
    const { clippings, api } = await showAnswered(before);

    clippings.refresh();
    await api.answer(2, answer);

    expect(clippings.element.textContent).toBe(shown);
  });
});
