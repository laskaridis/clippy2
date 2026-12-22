// @ts-check
import { BASE_URL } from "../config.js";

/**
 * Whether the user is logged in to the web app, as far as the extension can tell.
 * @enum {string}
 */
export const SessionState = Object.freeze({
  LoggedIn: "logged_in",
  LoggedOut: "logged_out",
  Unreachable: "unreachable",
});

/**
 * Asks the web app whether its session cookie belongs to a logged in user. Any answer other than the API's 204 or
 * 401 means the web app could not answer, so it is never mistaken for a login state.
 * @param {typeof fetch} fetch
 * @returns {Promise<SessionState>}
 */
export async function checkSession(fetch) {
  let response;
  try {
    response = await fetch(`${BASE_URL}/api/v1/session`, {
      method: "GET",
      credentials: "include",
      headers: { Accept: "application/json" },
    });
  } catch {
    return SessionState.Unreachable;
  }
  if (response.status === 204) return SessionState.LoggedIn;
  if (response.status === 401) return SessionState.LoggedOut;
  return SessionState.Unreachable;
}
