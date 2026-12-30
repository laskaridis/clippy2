import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { BASE_URL } from "../config.js";
import { createClippyApi } from "./api.js";

const CLIPPING = { text: "selected text", url: "https://example.com/article", title: "An article" };

function buildFetchAnswering(status, body = null) {
  return vi.fn().mockImplementation(async () => new Response(body, { status }));
}

function buildFailingFetch() {
  return vi.fn().mockRejectedValue(new TypeError("Failed to fetch"));
}

const validationErrors = (errors) => JSON.stringify({ errors });

describe("checkSession", () => {
  test("asks the session API with the session cookie", async () => {
    const fetch = buildFetchAnswering(204);

    await createClippyApi(fetch).checkSession();

    expect(fetch).toHaveBeenCalledExactlyOnceWith(`${BASE_URL}/api/v1/session`, {
      method: "GET",
      credentials: "include",
      headers: { Accept: "application/json" },
    });
  });

  test("succeeds when the API answers 204", async () => {
    expect(await createClippyApi(buildFetchAnswering(204)).checkSession()).toEqual({ ok: true });
  });

  test.each([
    ["a JSON", JSON.stringify({ error: "unauthenticated" })],
    ["an HTML", "<html>Login</html>"],
  ])("reports unauthenticated when the API answers 401 with %s body", async (_label, body) => {
    const result = await createClippyApi(buildFetchAnswering(401, body)).checkSession();

    expect(result).toEqual({ ok: false, reason: "unauthenticated" });
  });

  test.each([200, 302, 400, 403, 404, 500, 503])("reports failed when the API answers %i", async (status) => {
    const result = await createClippyApi(buildFetchAnswering(status)).checkSession();

    expect(result).toEqual({ ok: false, reason: "failed" });
  });

  test("reports failed for a 422, because only a clipping can have a text error", async () => {
    const fetch = buildFetchAnswering(422, validationErrors({ text: [{ error: "too_long" }] }));

    expect(await createClippyApi(fetch).checkSession()).toEqual({ ok: false, reason: "failed" });
  });

  test("reports unreachable when no answer arrives", async () => {
    const result = await createClippyApi(buildFailingFetch()).checkSession();

    expect(result).toEqual({ ok: false, reason: "unreachable" });
  });
});

describe("createClipping", () => {
  function sentBody(fetch) {
    const [, init] = fetch.mock.calls[0];
    return JSON.parse(init.body);
  }

  describe("the request", () => {
    // Matches the headers exactly, so it also proves that no Authorization header is sent.
    test("POSTs JSON to the clippings API with the session cookie", async () => {
      const fetch = buildFetchAnswering(201);

      await createClippyApi(fetch).createClipping(CLIPPING);

      expect(fetch).toHaveBeenCalledExactlyOnceWith(`${BASE_URL}/api/v1/clippings`, {
        method: "POST",
        credentials: "include",
        headers: { "Content-Type": "application/json", Accept: "application/json" },
        body: expect.any(String),
      });
    });

    test("sends only the text, url and title, leaving host and time to the server", async () => {
      const fetch = buildFetchAnswering(201);

      await createClippyApi(fetch).createClipping(CLIPPING);

      expect(sentBody(fetch)).toEqual({ clipping: CLIPPING });
    });

    test.each([
      ["line breaks, outer whitespace, markup and non-ASCII", "  <b>first</b> & line\nδεύτερη ✓\n"],
      ["only whitespace, which the server judges", "\n\n  \t\n"],
      ["over 50,000 characters, which the server judges", "a".repeat(50_001)],
    ])("sends a text as given with %s", async (_label, text) => {
      const fetch = buildFetchAnswering(201);

      await createClippyApi(fetch).createClipping({ ...CLIPPING, text });

      expect(sentBody(fetch).clipping.text).toBe(text);
    });

    test("sends the url as given, with its query and fragment", async () => {
      const fetch = buildFetchAnswering(201);
      const url = "https://example.com/article?page=2&q=a%20b#section";

      await createClippyApi(fetch).createClipping({ ...CLIPPING, url });

      expect(sentBody(fetch).clipping.url).toBe(url);
    });

    test("leaves out a missing url and title", async () => {
      const fetch = buildFetchAnswering(201);

      const result = await createClippyApi(fetch).createClipping({ text: "text", url: undefined, title: undefined });

      expect(sentBody(fetch)).toEqual({ clipping: { text: "text" } });
      expect(result).toEqual({ ok: true });
    });

    test("sends one request per call, so clipping the same text twice creates two clippings", async () => {
      const fetch = buildFetchAnswering(201);
      const api = createClippyApi(fetch);

      await api.createClipping(CLIPPING);
      await api.createClipping(CLIPPING);

      expect(fetch).toHaveBeenCalledTimes(2);
    });
  });

  describe("the result", () => {
    // Whatever its body, a 201 means that the clipping was saved.
    test.each([
      ["a JSON", "{}"],
      ["an empty", null],
      ["a non-JSON", "Created"],
    ])("succeeds when the API answers 201 with %s body", async (_label, body) => {
      const result = await createClippyApi(buildFetchAnswering(201, body)).createClipping(CLIPPING);

      expect(result).toEqual({ ok: true });
    });

    const tooLong = { error: "too_long", count: 50000 };
    const blank = { error: "blank" };

    // [label, status, body, reason]
    const FAILURES = [
      ["401 unauthenticated", 401, JSON.stringify({ error: "unauthenticated" }), "unauthenticated"],
      ["401 with a non-JSON body", 401, "<html>Login</html>", "unauthenticated"],
      ["422 text too_long", 422, validationErrors({ text: [tooLong] }), "too_long"],
      [
        "422 text too_long with a url error",
        422,
        validationErrors({ text: [tooLong], url: [{ error: "invalid" }] }),
        "too_long",
      ],
      ["422 text blank and too_long", 422, validationErrors({ text: [blank, tooLong] }), "too_long"],
      ["422 text blank", 422, validationErrors({ text: [blank] }), "blank"],
      ["422 text blank with a url error", 422, validationErrors({ url: [blank], text: [blank] }), "blank"],
      ["422 url blank only", 422, validationErrors({ url: [blank] }), "failed"],
      ["422 url invalid only", 422, validationErrors({ url: [{ error: "invalid" }] }), "failed"],
      ["422 unknown text code", 422, validationErrors({ text: [{ error: "taken" }] }), "failed"],
      ["422 non-JSON body", 422, "Unprocessable", "failed"],
      ["422 empty body", 422, null, "failed"],
      ["422 JSON null", 422, "null", "failed"],
      ["422 JSON without errors", 422, JSON.stringify({ error: "nope" }), "failed"],
      ["422 text errors not an array", 422, validationErrors({ text: "too_long" }), "failed"],
      ["422 text error entries not objects", 422, validationErrors({ text: ["too_long", null] }), "failed"],
      ["200 instead of 201", 200, "{}", "failed"],
      ["400 bad request", 400, JSON.stringify({ error: "bad_request" }), "failed"],
      ["403 forbidden origin", 403, JSON.stringify({ error: "forbidden_origin" }), "failed"],
      ["404", 404, "Not Found", "failed"],
      ["500", 500, "{}", "failed"],
      ["503", 503, "Service Unavailable", "failed"],
    ].map(([label, status, body, reason]) => ({ label, status, body, reason }));

    test.each(FAILURES)("reports $reason for a $label", async ({ status, body, reason }) => {
      const result = await createClippyApi(buildFetchAnswering(status, body)).createClipping(CLIPPING);

      expect(result).toEqual({ ok: false, reason });
    });

    test("reports failed when the connection drops while a 422 is read", async () => {
      const body = new ReadableStream({ start: (controller) => controller.error(new TypeError("network error")) });

      const result = await createClippyApi(buildFetchAnswering(422, body)).createClipping(CLIPPING);

      expect(result).toEqual({ ok: false, reason: "failed" });
    });

    test("reports unreachable when no answer arrives", async () => {
      const result = await createClippyApi(buildFailingFetch()).createClipping(CLIPPING);

      expect(result).toEqual({ ok: false, reason: "unreachable" });
    });
  });
});

describe("listClippings", () => {
  const PAGE_URL = "https://example.com/article";
  const EMPTY_PAGE = JSON.stringify({ clippings: [], next_cursor: null });

  function sentQuery(fetch) {
    const [requestUrl] = fetch.mock.calls[0];
    return requestUrl.slice(requestUrl.indexOf("?") + 1);
  }

  describe("the request", () => {
    // Matches the whole URL, because the API refuses a blank cursor.
    test.each([
      ["no cursor", { url: PAGE_URL }],
      ["an undefined cursor", { url: PAGE_URL, cursor: undefined }],
    ])("GETs a page's newest clippings with the session cookie, given %s", async (_label, query) => {
      const fetch = buildFetchAnswering(200, EMPTY_PAGE);

      await createClippyApi(fetch).listClippings(query);

      expect(fetch).toHaveBeenCalledExactlyOnceWith(
        `${BASE_URL}/api/v1/clippings?url=https%3A%2F%2Fexample.com%2Farticle`,
        { method: "GET", credentials: "include", headers: { Accept: "application/json" } },
      );
    });

    // Asserts the raw query, because decoding it could hide a character that Rack reads differently.
    test.each([
      [
        "a url, which it sends whole, with its fragment",
        { url: "https://example.com/a;b?q=100%25&r=1+1&s=%ZZ#c" },
        "url=https%3A%2F%2Fexample.com%2Fa%3Bb%3Fq%3D100%2525%26r%3D1%2B1%26s%3D%25ZZ%23c",
      ],
      [
        "a cursor",
        { url: PAGE_URL, cursor: "a+b/c==;d&e%f--9" },
        "url=https%3A%2F%2Fexample.com%2Farticle&cursor=a%2Bb%2Fc%3D%3D%3Bd%26e%25f--9",
      ],
    ])("percent-encodes %s", async (_label, query, expected) => {
      const fetch = buildFetchAnswering(200, EMPTY_PAGE);

      await createClippyApi(fetch).listClippings(query);

      expect(sentQuery(fetch)).toBe(expected);
    });
  });

  describe("the result", () => {
    test("has the id, text and labels of each clipping, unchanged and in order, and the next cursor", async () => {
      const source = { url: PAGE_URL, title: "An article", host: "example.com", clipped_at: "2026-12-22T10:00:00Z" };
      const text = "  <b>first</b> & line\nδεύτερη ✓\n";
      const body = JSON.stringify({
        clippings: [
          { id: 2, text, ...source, labels: ["b", "a", "É"] },
          { id: 1, text: "older", ...source, labels: [] },
        ],
        next_cursor: "abc--1",
      });

      const result = await createClippyApi(buildFetchAnswering(200, body)).listClippings({ url: PAGE_URL });

      expect(result).toEqual({
        ok: true,
        clippings: [
          { id: 2, text, labels: ["b", "a", "É"] },
          { id: 1, text: "older", labels: [] },
        ],
        nextCursor: "abc--1",
      });
    });

    test("is a success without clippings or a next cursor for a page that has none", async () => {
      const result = await createClippyApi(buildFetchAnswering(200, EMPTY_PAGE)).listClippings({ url: PAGE_URL });

      expect(result).toEqual({ ok: true, clippings: [], nextCursor: null });
    });

    test.each([
      ["a JSON", JSON.stringify({ error: "unauthenticated" })],
      ["an HTML", "<html>Login</html>"],
    ])("reports unauthenticated for a 401 with %s body", async (_label, body) => {
      const result = await createClippyApi(buildFetchAnswering(401, body)).listClippings({ url: PAGE_URL });

      expect(result).toEqual({ ok: false, reason: "unauthenticated" });
    });

    test("reports unreachable when no answer arrives", async () => {
      const result = await createClippyApi(buildFailingFetch()).listClippings({ url: PAGE_URL });

      expect(result).toEqual({ ok: false, reason: "unreachable" });
    });

    // A 414 answers a page URL that is too long for a GET.
    test.each([201, 400, 403, 404, 414, 500, 503])("reports failed for a %i", async (status) => {
      const result = await createClippyApi(buildFetchAnswering(status, EMPTY_PAGE)).listClippings({ url: PAGE_URL });

      expect(result).toEqual({ ok: false, reason: "failed" });
    });

    test("reports failed for a 422, because only a new clipping can have a text error", async () => {
      const fetch = buildFetchAnswering(422, validationErrors({ text: [{ error: "too_long" }] }));

      expect(await createClippyApi(fetch).listClippings({ url: PAGE_URL })).toEqual({ ok: false, reason: "failed" });
    });

    test.each([
      ["an HTML body", "<html>Clippy</html>"],
      ["an empty body", null],
      ["JSON null", "null"],
      ["an array", "[]"],
      ["an empty object", "{}"],
      ["clippings that are not an array", JSON.stringify({ clippings: {}, next_cursor: null })],
      ["a clipping that is null", JSON.stringify({ clippings: [null], next_cursor: null })],
      ["a clipping without an id", JSON.stringify({ clippings: [{ text: "a", labels: [] }], next_cursor: null })],
      ["a clipping without a text", JSON.stringify({ clippings: [{ id: 1, labels: [] }], next_cursor: null })],
      [
        "a text that is not a string",
        JSON.stringify({ clippings: [{ id: 1, text: 2, labels: [] }], next_cursor: null }),
      ],
      ["no next cursor", JSON.stringify({ clippings: [] })],
      ["a next cursor that is a number", JSON.stringify({ clippings: [], next_cursor: 1 })],
    ])("reports failed for a 200 with %s", async (_label, body) => {
      const result = await createClippyApi(buildFetchAnswering(200, body)).listClippings({ url: PAGE_URL });

      expect(result).toEqual({ ok: false, reason: "failed" });
    });

    test.each([
      ["missing", undefined],
      ["null", null],
      ["a string", "Ruby"],
      ["an object", {}],
      ["an array with a number", [1]],
      ["an array with null", [null]],
      ["an array with a string and a number", ["Ruby", 1]],
      ["an array with an object", [{ name: "Ruby" }]],
    ])("reports failed when the labels of only one clipping are %s", async (_label, labels) => {
      const clippings = [
        { id: 2, text: "a", labels: ["Ruby"] },
        { id: 1, text: "b", labels },
      ];
      const fetch = buildFetchAnswering(200, JSON.stringify({ clippings, next_cursor: null }));

      expect(await createClippyApi(fetch).listClippings({ url: PAGE_URL })).toEqual({ ok: false, reason: "failed" });
    });

    test("reports failed when the connection drops while the clippings are read", async () => {
      const body = new ReadableStream({ start: (controller) => controller.error(new TypeError("network error")) });

      const result = await createClippyApi(buildFetchAnswering(200, body)).listClippings({ url: PAGE_URL });

      expect(result).toEqual({ ok: false, reason: "failed" });
    });
  });
});

describe("after a failure", () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  test.each([
    { operation: "createClipping", input: CLIPPING, answer: "no answer", buildFetch: buildFailingFetch },
    { operation: "createClipping", input: CLIPPING, answer: "a 500", buildFetch: () => buildFetchAnswering(500) },
    { operation: "listClippings", input: { url: CLIPPING.url }, answer: "no answer", buildFetch: buildFailingFetch },
    {
      operation: "listClippings",
      input: { url: CLIPPING.url },
      answer: "a 500",
      buildFetch: () => buildFetchAnswering(500),
    },
  ])("$operation does not retry later after $answer", async ({ operation, input, buildFetch }) => {
    const fetch = buildFetch();

    await createClippyApi(fetch)[operation](input);
    await vi.advanceTimersByTimeAsync(10 * 60 * 1000);

    expect(fetch).toHaveBeenCalledOnce();
  });
});
