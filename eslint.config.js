import js from "@eslint/js";

export default [
  js.configs.recommended,
  {
    languageOptions: {
      ecmaVersion: "latest",
      sourceType: "module",
      globals: {
        node: true,
        fetch: true,
        crypto: true,
        URL: true,
        AbortSignal: true,
        process: true,
        console: true,
      },
    },
    rules: {
      "no-unused-vars": "warn",
    },
  },
];