module.exports = {
  extends: ["html-validate:recommended"],
  elements: ["html5"],
  rules: {
    // Void tags in index.html are written as <meta />, <link />, and <input />.
    "void-style": ["error", { style: "selfclosing" }],
  },
};
