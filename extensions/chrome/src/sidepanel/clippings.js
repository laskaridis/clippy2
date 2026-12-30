// @ts-check
// Loads and draws the user's clippings of one page. The side panel creates a new one for each page.
import { FailureReason } from "../shared/api.js";
import { buildMessage, buildUnreachableMessage } from "./messages.js";

const PREVIEW_LENGTH = 300;

/**
 * @typedef {import("../shared/api.js").Clipping} Clipping
 * @typedef {import("../shared/api.js").ClippingsPage} ClippingsPage
 *
 * The newest clippings, as the Web API answers without a cursor.
 * @typedef {Pick<ClippingsPage, "clippings" | "nextCursor">} NewestPage
 *
 * The clippings on show. Its state lives and dies with it, so what is still loading for a replaced list cannot affect
 * the next one. `newest` is the page it was drawn from. `nextCursor` moves on as older clippings are added, and is null
 * when there are no clippings older than those listed.
 * @typedef {{ newest: NewestPage, items: HTMLUListElement, loadMore: HTMLDivElement, nextCursor: string | null,
 *   isLoadingOlder: boolean }} List
 */

export class Clippings {
  /** Shows the clippings. The side panel puts it on the page. */
  element = document.createElement("section");

  /** @type {Pick<import("../shared/api.js").ClippyApi, "listClippings">} */
  #api;
  /** @type {string | null} */
  #url;
  /** @type {() => void} */
  #onLoggedOut;

  /** @type {List | undefined} undefined while no clippings are listed */
  #list;

  // Requests are numbered in the order they are sent, to tell which answers arrive too late.
  #lastRequest = 0;
  #lastLoaded = 0;
  #lastLoggedOut = 0;

  /**
   * Starts loading the clippings of the page at `url`, which is null for a page that cannot be clipped.
   * @param {{ api: Pick<import("../shared/api.js").ClippyApi, "listClippings">, url: string | null,
   *   onLoggedOut: () => void }} options `onLoggedOut` is called when the Web API answers that the user is logged out
   */
  constructor({ api, url, onLoggedOut }) {
    this.#api = api;
    this.#url = url;
    this.#onLoggedOut = onLoggedOut;
    if (url === null) this.#draw({ clippings: [], nextCursor: null });
    this.refresh();
  }

  /** Loads the newest clippings again. What is shown stays until they arrive, and after that if nothing changed. */
  async refresh() {
    if (this.#url === null) return;

    const request = ++this.#lastRequest;
    const result = await this.#api.listClippings({ url: this.#url });
    // Neither a later failure nor a later "Load more" says anything about the newest clippings.
    if (this.#precedesLogout(request) || request < this.#lastLoaded) return;

    if (result.ok) {
      this.#lastLoaded = request;
      this.#showNewest(result);
    } else if (result.reason === FailureReason.Unauthenticated) {
      this.#reportLoggedOut(request);
    } else if (!this.#list) {
      this.element.replaceChildren(buildUnreachableMessage());
    }
  }

  /**
   * Adds the next older clippings to `list`, without redrawing what the user may have expanded or focused.
   * @param {List} list
   */
  async #loadOlder(list) {
    if (list.isLoadingOlder) return;

    const request = ++this.#lastRequest;
    list.isLoadingOlder = true;
    // "Load more" is only on show for a page with a URL and a next cursor.
    const query = /** @type {{ url: string, cursor: string }} */ ({ url: this.#url, cursor: list.nextCursor });
    const result = await this.#api.listClippings(query);
    list.isLoadingOlder = false;
    if (this.#precedesLogout(request) || list !== this.#list) return;

    list.loadMore.querySelector("p")?.remove();
    if (result.ok) addOlder(list, result);
    else if (result.reason === FailureReason.Unauthenticated) this.#reportLoggedOut(request);
    else list.loadMore.append(buildUnreachableMessage());
  }

  /** @param {number} request */
  #reportLoggedOut(request) {
    this.#lastLoggedOut = request;
    this.#onLoggedOut();
  }

  /** @param {number} request */
  #precedesLogout(request) {
    return request < this.#lastLoggedOut;
  }

  /** @param {NewestPage} newest */
  #showNewest(newest) {
    // Drawing the same list again would undo what the user expanded or added.
    if (this.#list && isUnchanged(this.#list.newest, newest)) return;
    this.#draw(newest);
  }

  /** @param {NewestPage} newest */
  #draw(newest) {
    const { clippings, nextCursor } = newest;
    this.#list = undefined;
    if (clippings.length === 0) {
      this.element.replaceChildren(buildMessage("No clippings for this page yet."));
      return;
    }

    const items = document.createElement("ul");
    items.append(...clippings.map(buildListItem));
    const loadMore = document.createElement("div");
    const list = { newest, items, loadMore, nextCursor, isLoadingOlder: false };
    loadMore.append(buildButton("Load more", () => this.#loadOlder(list)));
    this.#list = list;
    this.element.replaceChildren(items, ...(nextCursor === null ? [] : [loadMore]));
  }
}

/**
 * @param {NewestPage} before
 * @param {NewestPage} after
 */
function isUnchanged(before, after) {
  return describeChangeable(before) === describeChangeable(after);
}

/**
 * Leaves out the texts, because only the labels of a saved clipping can change.
 * @param {NewestPage} newest
 */
function describeChangeable({ clippings, nextCursor }) {
  return JSON.stringify([nextCursor, clippings.map(({ id, labels }) => [id, labels])]);
}

/**
 * @param {List} list
 * @param {ClippingsPage} older
 */
function addOlder(list, { clippings, nextCursor }) {
  list.items.append(...clippings.map(buildListItem));
  list.nextCursor = nextCursor;
  if (nextCursor === null) list.loadMore.remove();
}

/** @param {Clipping} clipping */
function buildListItem({ text, labels }) {
  const item = document.createElement("li");
  const preview = findPreview(text);
  const labelList = labels.length === 0 ? [] : [buildLabelList(labels)];
  item.append(buildMessage(preview ?? text));
  if (preview !== undefined) {
    item.append(buildButton("Show more", () => item.replaceChildren(buildMessage(text), ...labelList)));
  }
  item.append(...labelList);
  return item;
}

/** @param {string[]} labels */
function buildLabelList(labels) {
  const list = document.createElement("ul");
  list.ariaLabel = "Labels";
  for (const label of labels) {
    const item = document.createElement("li");
    item.textContent = label;
    list.append(item);
  }
  return list;
}

/**
 * Counts code points instead of UTF-16 units, so an emoji is one character and is never cut in half.
 * @param {string} text
 * @returns {string | undefined} undefined when the text is short enough to show in full
 */
function findPreview(text) {
  const characters = Array.from(text);
  return characters.length > PREVIEW_LENGTH ? `${characters.slice(0, PREVIEW_LENGTH).join("")}…` : undefined;
}

/**
 * @param {string} label
 * @param {() => void} onClick
 */
function buildButton(label, onClick) {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = label;
  button.addEventListener("click", onClick);
  return button;
}
