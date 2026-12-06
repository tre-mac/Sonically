/** @type {import("stylelint").Config} */
export default {
  extends: "stylelint-config-recommended",
  rules: {
    // `.visually-hidden` uses the classic `clip: rect()` pattern. `clip` is
    // deprecated, but it still hides that label and there is no one-property
    // replacement that keeps the same rule.
    "property-no-deprecated": [true, { ignoreProperties: ["clip"] }],
    // Hover selectors are more specific than the :disabled and :focus-visible
    // rules that follow them, and those rules set different properties. The
    // source order matches the stylesheet and is not a cascade bug.
    "no-descending-specificity": null,
  },
};
