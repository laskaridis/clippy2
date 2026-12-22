import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    coverage: {
      include: ["src/**/*.js"],
      thresholds: { 100: true },
    },
  },
});
