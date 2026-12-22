import { describe, expect, test, vi } from "vitest";
import { BASE_URL } from "../config.js";
import { checkSession, SessionState } from "../lib/session.js";

function buildFetchAnswering(status) {
  return vi.fn().mockResolvedValue(new Response(null, { status }));
}

describe("checkSession", () => {
  test("asks the session API with the session cookie", async () => {
    const fetch = buildFetchAnswering(204);

    await checkSession(fetch);

    expect(fetch).toHaveBeenCalledWith(`${BASE_URL}/api/v1/session`, {
      method: "GET",
      credentials: "include",
      headers: { Accept: "application/json" },
    });
  });

  test("reports logged in when the API answers 204", async () => {
    expect(await checkSession(buildFetchAnswering(204))).toBe(SessionState.LoggedIn);
  });

  test("reports logged out when the API answers 401", async () => {
    expect(await checkSession(buildFetchAnswering(401))).toBe(SessionState.LoggedOut);
  });

  test.each([200, 302, 403, 404, 500])("reports unreachable when the API answers %i", async (status) => {
    expect(await checkSession(buildFetchAnswering(status))).toBe(SessionState.Unreachable);
  });

  test("reports unreachable when the request fails", async () => {
    const fetch = vi.fn().mockRejectedValue(new TypeError("Failed to fetch"));

    expect(await checkSession(fetch)).toBe(SessionState.Unreachable);
  });
});
