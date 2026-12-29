// ===== config.js — the only place environment settings live =====

// The pipeline copies the same files to staging and PROD, so the page picks its API by hostname.
// Only sonically.dev uses the staging API. Every other address, including localhost, uses the live one.
const LIVE_API_URL = "https://pl9ecldw98.execute-api.us-east-1.amazonaws.com";
const STAGING_API_URL = "https://cenzgft1i3.execute-api.us-east-1.amazonaws.com";

const CONFIG = {
  API_BASE_URL: location.hostname === "sonically.dev" ? STAGING_API_URL : LIVE_API_URL, // API Gateway invoke URL (no trailing slash), used by /chat and /recommend
  // Optional full URL for the recommend Lambda (e.g. a Lambda function URL). Empty = API_BASE_URL + "/recommend",
  // the API Gateway route in front of the same Lambda, whose CORS settings live on the API.
  RECOMMEND_URL: "",
  MOCK: {                  // Per-feature switch: true = fake data from mock.js, false = call the live API
    recommend: false,      // Features 1+2 (search → songs): live POST /recommend (Lambda → Bedrock knowledge base)
    chat: false,           // Feature 4 (chatbot): uses the live POST /chat endpoint
  },
  REQUEST_TIMEOUT_MS: 15000, // Abort requests that hang longer than 15s (Bedrock can be slow, but not that slow)
  RECOMMEND_TIMEOUT_MS: 29000, // Knowledge base retrieve + generate is slower than chat. Keep this under the Lambda's own timeout
  CHAT_HISTORY_LIMIT: 6,   // Only send the last 6 messages to /chat (keeps Bedrock token cost down)

  // Client-side error reporting. Leave SENTRY_DSN empty and js/sentry.js never loads the SDK,
  // so the site behaves exactly as it does without Sentry. The DSN is a public browser key
  // (everyone who loads the page can see it). It is not an AWS or Spotify secret. See the README.
  SENTRY_DSN: "",                 // Paste the Browser JavaScript project's DSN here to turn reporting on
  SENTRY_ENVIRONMENT: "production", // Event environment tag, used only after a DSN is set
  SENTRY_RELEASE: "",             // Optional release name, such as a git sha. Empty omits the field
  SENTRY_SAMPLE_RATE: 1,          // Fraction of events to send, from 0 to 1
};

// Note: never put AWS keys or the Spotify secret here. Everything in this repo is public in the browser.
