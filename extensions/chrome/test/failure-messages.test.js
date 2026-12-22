import { describe, expect, test } from "vitest";
import { FailureReason } from "../shared/api.js";
import { describeFailureReason } from "../shared/failure-messages.js";

describe("describeFailureReason", () => {
  test.each([
    [FailureReason.Unreachable, "Clippy could not be reached."],
    [FailureReason.Unauthenticated, "You are not logged in to Clippy."],
    [FailureReason.TooLong, "The selection is too long to clip."],
    [FailureReason.Blank, "There is no text to clip."],
    [FailureReason.Failed, "The clip could not be saved."],
  ])("describes %s without asking for a click", (reason, text) => {
    expect(describeFailureReason(reason)).toBe(text);
  });
});
