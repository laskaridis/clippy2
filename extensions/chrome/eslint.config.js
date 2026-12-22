import js from "@eslint/js";
import vitest from "@vitest/eslint-plugin";
import prettier from "eslint-config-prettier/flat";
import noUnsanitized from "eslint-plugin-no-unsanitized";
import playwright from "eslint-plugin-playwright";
import sonarjs from "eslint-plugin-sonarjs";
import globals from "globals";

export default [
  { ignores: ["node_modules/", "test-results/", "playwright-report/"] },
  js.configs.recommended,
  sonarjs.configs.recommended,
  // Clipped text and server responses end up in the side panel, so unsafe DOM writes must not slip in.
  noUnsanitized.configs.recommended,
  {
    languageOptions: { globals: { ...globals.browser, ...globals.webextensions } },
    rules: {
      complexity: ["error", 7],
      "max-depth": ["error", 3],
      "max-params": ["error", 3],
    },
  },
  {
    // The context menu, side panel and test pages must work on http:// pages too, so these files name http:// URLs.
    files: [
      "src/background/menu.js",
      "src/background/menu.test.js",
      "src/sidepanel/sidepanel.test.js",
      "e2e/fixtures.js",
    ],
    rules: { "sonarjs/no-clear-text-protocols": "off" },
  },
  // The service worker and the side panel share code only through shared/, which depends on neither. Tests may import
  // across, for example to prove the service worker loads every module.
  ...Object.entries({ background: ["sidepanel"], sidepanel: ["background"], shared: ["background", "sidepanel"] }).map(
    ([folder, forbidden]) => ({
      files: [`src/${folder}/**/*.js`],
      ignores: ["**/*.test.js"],
      rules: { "no-restricted-imports": ["error", { patterns: forbidden.map((name) => `**/${name}/**`) }] },
    }),
  ),
  { files: ["**/*.test.js"], ...vitest.configs.recommended, languageOptions: { globals: globals.node } },
  {
    files: ["e2e/**/*.js", "playwright.config.js"],
    ...playwright.configs["flat/recommended"],
    languageOptions: { globals: globals.node },
    rules: {
      ...playwright.configs["flat/recommended"].rules,
      "playwright/expect-expect": ["warn", { assertFunctionNames: ["expectFailure"] }],
    },
  },
  {
    // Proving the ! badge does not clear needs a real wait past the clear delay, in the extension's service worker.
    files: ["e2e/failures.e2e.js"],
    rules: { "playwright/no-wait-for-timeout": "off" },
  },
  // Last, so formatting is left to Prettier.
  prettier,
];
