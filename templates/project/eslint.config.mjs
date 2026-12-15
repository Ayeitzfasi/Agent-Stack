// The project's lint rules (eslint flat config). The default stack's starting point:
// eslint's recommended rules and typescript-eslint's. A project on another stack replaces it.
import js from "@eslint/js";
import tseslint from "typescript-eslint";

export default tseslint.config(
  {
    ignores: [
      "node_modules/",
      "dist/",
      "build/",
      "coverage/",
      ".wrangler/",
      "test-results/",
      "playwright-report/",
    ],
  },
  js.configs.recommended,
  ...tseslint.configs.recommended,
);
