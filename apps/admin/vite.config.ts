/// <reference types="vitest/config" />
import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

// `npm run dev` proxies /api to a local course-service (bash init.sh), like nginx does in production (D-068).
export default defineConfig({
  plugins: [react()],
  server: { proxy: { "/api": "http://localhost:8100" } },
  build: { sourcemap: false, assetsInlineLimit: 0 },
  test: {
    environment: "jsdom",
    globals: true,
    setupFiles: ["./src/test/setup.ts"],
    css: false,
  },
});
