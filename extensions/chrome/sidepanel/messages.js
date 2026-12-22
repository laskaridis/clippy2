// @ts-check
// What the side panel tells the user, always written to the page as text.

/** @param {string} text */
export function buildMessage(text) {
  const message = document.createElement("p");
  message.textContent = text;
  return message;
}

/** Covers every failure but a logout, because to the user they are all the same as no answer. */
export function buildUnreachableMessage() {
  return buildMessage("Clippy could not be reached.");
}
