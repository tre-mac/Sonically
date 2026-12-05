import js from "@eslint/js";
import globals from "globals";

// Top-level `const` in classic scripts is visible to the other files on the
// page, but ESLint lints one file at a time. These names are the shared
// bindings (see index.html for load order).
const pageGlobals = {
  CONFIG: "writable",
  Storage: "writable",
  Mock: "writable",
  Api: "writable",
  Results: "writable",
  Search: "writable",
  Vibe: "writable",
  Chatbot: "writable",
  Billboard: "writable",
  Underground: "writable",
  spotifyHref: "writable",
};

export default [
  {
    ignores: ["node_modules/**", "playwright-report/**", "test-results/**"],
  },
  js.configs.recommended,
  {
    files: ["js/**/*.js"],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: "script",
      globals: {
        ...globals.browser,
        ...pageGlobals,
      },
    },
    rules: {
      // Each feature file declares one of the globals above. That is the
      // binding the other files call, not an accidental redeclaration.
      "no-redeclare": "off",
      // Mock functions keep the live API's parameter list, and several catch
      // blocks intentionally ignore the error after showing a fallback.
      // The names below are the page-wide bindings each file exports for the
      // others; ESLint cannot see those cross-file uses.
      "no-unused-vars": ["error", {
        args: "none",
        caughtErrors: "none",
        ignoreRestSiblings: true,
        varsIgnorePattern: "^(CONFIG|Storage|Mock|Api|Results|Search|Vibe|Chatbot|Billboard|Underground|spotifyHref)$",
      }],
    },
  },
  {
    files: ["tests/**/*.{js,mjs}"],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: "module",
      globals: {
        ...globals.node,
      },
    },
  },
  {
    files: ["playwright.config.js"],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: "commonjs",
      globals: {
        ...globals.node,
      },
    },
  },
];
