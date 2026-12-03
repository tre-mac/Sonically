// ===== config.js — the only place environment settings live =====

const CONFIG = {
  API_BASE_URL: "https://pl9ecldw98.execute-api.us-east-1.amazonaws.com", // Live API Gateway invoke URL (no trailing slash)
  MOCK: {                  // Per-feature switch: true = fake data from mock.js, false = call the live API
    recommend: true,       // Features 1+2 (search → songs): mock until POST /recommend is live
    chat: false,           // Feature 4 (chatbot): uses the live POST /chat endpoint
    vibe: true,            // Feature 3 (weekly vibe): mock until GET /vibe is live
  },
  REQUEST_TIMEOUT_MS: 15000, // Abort requests that hang longer than 15s (Bedrock can be slow, but not that slow)
  CHAT_HISTORY_LIMIT: 6,   // Only send the last 6 messages to /chat (keeps Bedrock token cost down)
};

// Note: never put AWS keys or the Spotify secret here. Everything in this repo is public in the browser.
