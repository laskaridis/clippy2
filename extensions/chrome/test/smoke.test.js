import { expect, test } from "vitest";
import { BASE_URL } from "../config.js";

test("config exposes the web app base URL", () => {
  expect(BASE_URL).toMatch(/^https?:\/\//);
});
