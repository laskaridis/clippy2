import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    coverage: {
      include: ["{background,sidepanel,shared}/**/*.js", "config.js"],
      thresholds: { 100: true },
    },
  },
});
