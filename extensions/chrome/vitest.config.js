import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    // The e2e/ folder holds Playwright tests, which run against the web app with `pnpm test:e2e`.
    include: ["test/**/*.test.js"],
    coverage: {
      provider: "v8",
      enabled: true,
      // The extension's own code: the entry points and lib/. Config files and tests are left out.
      include: ["*.js", "lib/**/*.js"],
      exclude: ["*.config.js"],
      reporter: ["text"],
      thresholds: { 100: true },
    },
  },
});
