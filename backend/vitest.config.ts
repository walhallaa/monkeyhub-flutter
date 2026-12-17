import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    // convex-test runs functions in an isolate that mimics the Convex V8
    // runtime, which is the point: it is where `crypto.subtle` inside a
    // MUTATION either works or does not.
    environment: "edge-runtime",
    server: { deps: { inline: ["convex-test"] } },
    include: ["convex/**/*.test.ts"],
    // The abuse guard (convex/trust.ts) would refuse the password-signup
    // fixtures most tests use. trust.test.ts switches it back on.
    env: { TRUST_GUARD_OFF: "1" },
  },
});
