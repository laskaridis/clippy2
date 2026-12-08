import {
  badgeText,
  clip,
  CROSS_ORIGIN_FRAME_URL,
  expect,
  logIn,
  openSelection,
  SAME_ORIGIN_FRAME_URL,
  savedTexts,
  shownNotificationIds,
  test,
} from "./fixtures.js";

const MULTI_LINE_TEXT = "First line\nSecond line\nThird line";
// Chrome's info.selectionText, which has no line breaks.
const SELECTION_TEXT = "First line Second line Third line";

test.beforeEach(async ({ context }) => {
  await logIn(context);
});

test("a multi-line selection is saved with its line breaks", async ({ context, extensionPage }) => {
  await openSelection(context, MULTI_LINE_TEXT);

  expect(await clip(extensionPage, { selectionText: SELECTION_TEXT })).toMatchObject({ outcome: { saved: true } });
  expect(await savedTexts(context)).toEqual([MULTI_LINE_TEXT]);
});

test("a saved clip shows a ✓ badge that clears by itself, and no notification", async ({
  context,
  extensionPage,
}) => {
  await openSelection(context, MULTI_LINE_TEXT);

  const { tabId, notifications } = await clip(extensionPage, { selectionText: SELECTION_TEXT });

  expect(await badgeText(extensionPage, tabId)).toBe("✓");
  await expect.poll(() => badgeText(extensionPage, tabId), { timeout: 5_000 }).toBe("");
  expect(notifications).toEqual([]);
  expect(await shownNotificationIds(extensionPage)).toEqual([]);
});

test("clipping the same text twice saves two clippings", async ({ context, extensionPage }) => {
  await openSelection(context, MULTI_LINE_TEXT);

  await clip(extensionPage, { selectionText: SELECTION_TEXT });
  await clip(extensionPage, { selectionText: SELECTION_TEXT });

  expect(await savedTexts(context)).toEqual([MULTI_LINE_TEXT, MULTI_LINE_TEXT]);
});

test("a selection in a same-origin iframe is saved with its line breaks", async ({ context, extensionPage }) => {
  await openSelection(context, MULTI_LINE_TEXT, SAME_ORIGIN_FRAME_URL);

  await clip(extensionPage, { selectionText: SELECTION_TEXT, frameUrl: SAME_ORIGIN_FRAME_URL });

  expect(await savedTexts(context)).toEqual([MULTI_LINE_TEXT]);
});

test("a selection in a cross-origin iframe is saved from Chrome's selection text", async ({
  context,
  extensionPage,
}) => {
  await openSelection(context, MULTI_LINE_TEXT, CROSS_ORIGIN_FRAME_URL);

  await clip(extensionPage, { selectionText: SELECTION_TEXT, frameUrl: CROSS_ORIGIN_FRAME_URL });

  expect(await savedTexts(context)).toEqual([SELECTION_TEXT]);
});
