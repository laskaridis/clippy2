// @ts-check
// The extension's only way to call the Web API. Callers get a result and never see a Response or a status code.
import { BASE_URL } from "../config.js";

/**
 * Why an operation did not succeed. Only `createClipping` can report `TooLong` or `Blank`.
 * @enum {string}
 */
export const FailureReason = Object.freeze({
  Unreachable: "unreachable",
  Unauthenticated: "unauthenticated",
  TooLong: "too_long",
  Blank: "blank",
  Failed: "failed",
});

/**
 * @typedef {{ ok: false, reason: FailureReason }} ApiFailure
 * @typedef {{ ok: true } | ApiFailure} ApiResult
 * @typedef {{ text: string | undefined, url: string | undefined, title: string | undefined }} NewClipping
 * @typedef {ReturnType<typeof createClippyApi>} ClippyApi
 */

/**
 * Its operations authenticate with the web app's session cookie. Their promises never reject because of the network
 * or an answer.
 * @param {typeof fetch} fetch
 */
export function createClippyApi(fetch) {
  return {
    /**
     * Succeeds when the user is logged in, and fails with `Unauthenticated` when the user is logged out.
     * @returns {Promise<ApiResult>}
     */
    async checkSession() {
      const response = await sendRequest(fetch, "/api/v1/session", {
        method: "GET",
        headers: { Accept: "application/json" },
      });
      if (response?.status === 204) return { ok: true };
      return { ok: false, reason: findFailureReason(response) };
    },

    /**
     * Saves a clipping. The server derives the host and clipped-at time, and judges the text.
     * @param {NewClipping} clipping
     * @returns {Promise<ApiResult>}
     */
    async createClipping({ text, url, title }) {
      const response = await sendRequest(fetch, "/api/v1/clippings", {
        method: "POST",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: JSON.stringify({ clipping: { text, url, title } }),
      });
      if (response?.status === 201) return { ok: true };
      if (response?.status === 422) return { ok: false, reason: findTextErrorReason(await readJsonBody(response)) };
      return { ok: false, reason: findFailureReason(response) };
    },
  };
}

/**
 * @param {typeof fetch} fetch
 * @param {string} path
 * @param {RequestInit} init
 * @returns {Promise<Response | undefined>} undefined when no answer arrived
 */
async function sendRequest(fetch, path, init) {
  try {
    return await fetch(`${BASE_URL}${path}`, { ...init, credentials: "include" });
  } catch {
    return undefined;
  }
}

/**
 * @param {Response | undefined} response
 * @returns {FailureReason}
 */
function findFailureReason(response) {
  if (!response) return FailureReason.Unreachable;
  return response.status === 401 ? FailureReason.Unauthenticated : FailureReason.Failed;
}

/**
 * Only text errors have their own reason. Url errors and unknown codes fall back to the generic one.
 * @param {any} body a 422 body, `{ errors: { text: [{ error: "<code>" }] } }` when well formed
 * @returns {FailureReason}
 */
function findTextErrorReason(body) {
  const textErrors = body?.errors?.text;
  if (!Array.isArray(textErrors)) return FailureReason.Failed;

  const codes = textErrors.map((detail) => detail?.error);
  if (codes.includes("too_long")) return FailureReason.TooLong;
  if (codes.includes("blank")) return FailureReason.Blank;
  return FailureReason.Failed;
}

/** @param {Response} response */
async function readJsonBody(response) {
  try {
    return await response.json();
  } catch {
    return undefined;
  }
}
