// @ts-check
// Loads and draws the user's clippings of one page. The side panel creates a new one for each page.
import { FailureReason } from "../shared/api.js";
import { buildMessage, buildUnreachableMessage } from "./messages.js";

const PREVIEW_LENGTH = 300;

/** @typedef {import("../shared/api.js").Clipping} Clipping */

export class Clippings {
  /** Shows the clippings. The side panel puts it on the page. */
  element = document.createElement("section");

  /** @type {Pick<import("../shared/api.js").ClippyApi, "listClippings">} */
  #api;
  /** @type {string | null} */
  #url;
  /** @type {() => void} */
  #onLoggedOut;

  /** @type {Clipping[]} */
  #listed = [];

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
    if (url === null) this.#draw([]);
    this.refresh();
  }

  /** Loads the newest clippings again. What is shown stays until they arrive. */
  async refresh() {
    if (this.#url === null) return;

    const request = ++this.#lastRequest;
    const result = await this.#api.listClippings({ url: this.#url });
    if (this.#isLate(request)) return;

    if (result.ok) {
      this.#lastLoaded = request;
      this.#draw(result.clippings);
    } else if (result.reason === FailureReason.Unauthenticated) {
      this.#lastLoggedOut = request;
      this.#onLoggedOut();
    } else if (this.#listed.length === 0) {
      this.element.replaceChildren(buildUnreachableMessage());
    }
  }

  /**
   * A later failure says nothing about the clippings, so it does not make an earlier answer late.
   * @param {number} request
   */
  #isLate(request) {
    return request < this.#lastLoggedOut || request < this.#lastLoaded;
  }

  /** @param {Clipping[]} clippings */
  #draw(clippings) {
    this.#listed = clippings;
    this.element.replaceChildren(
      clippings.length === 0 ? buildMessage("No clippings for this page yet.") : buildList(clippings),
    );
  }
}

/** @param {Clipping[]} clippings */
function buildList(clippings) {
  const list = document.createElement("ul");
  list.append(...clippings.map(buildListItem));
  return list;
}

/** @param {Clipping} clipping */
function buildListItem({ text }) {
  const item = document.createElement("li");
  const preview = findPreview(text);
  item.append(buildMessage(preview ?? text));
  if (preview !== undefined) item.append(buildShowMoreButton(() => item.replaceChildren(buildMessage(text))));
  return item;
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

/** @param {() => void} showFullText */
function buildShowMoreButton(showFullText) {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = "Show more";
  button.addEventListener("click", showFullText);
  return button;
}
