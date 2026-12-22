// @ts-check
import { FailureReason } from "./api.js";

/** @type {Readonly<Record<FailureReason, string>>} */
const FAILURE_DESCRIPTIONS = Object.freeze({
  [FailureReason.Unreachable]: "Clippy could not be reached.",
  [FailureReason.Unauthenticated]: "You are not logged in to Clippy.",
  [FailureReason.TooLong]: "The selection is too long to clip.",
  [FailureReason.Blank]: "There is no text to clip.",
  [FailureReason.Failed]: "The clip could not be saved.",
});

/**
 * Says why a clip was not saved, without telling the user to click anything.
 * @param {FailureReason} reason
 */
export function describeFailureReason(reason) {
  return FAILURE_DESCRIPTIONS[reason];
}
