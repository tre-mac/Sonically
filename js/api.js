// ===== api.js — the ONLY file that talks to the backend =====
// If an endpoint changes, update it here and in docs/api-contract.md. Nothing else should call fetch().

const Api = (() => {
  // Reports a failed call. The helper ignores anything except feature, failure, and status,
  // so a mood, chat message, or user id in `err` cannot be attached by accident.
  function reportApiFailure(feature, failure, status) {
    try {
      const client = globalThis.SentryClient;
      if (!client || typeof client.captureApiFailure !== "function") return;
      client.captureApiFailure({ feature: feature, failure: failure, status: status });
    } catch { /* the UI still shows the same error if reporting itself fails */ }
  }

  function shapeOk(feature, data) {
    if (feature === "recommend") return Boolean(data) && Array.isArray(data.songs);
    if (feature === "chat") return Boolean(data) && typeof data.reply === "string";
    if (feature === "vibe") return Boolean(data) && Array.isArray(data.days);
    return true;
  }

  // Shared request helper: adds JSON headers, a timeout, and turns HTTP errors into thrown Errors.
  // `feature` is recommend, chat, or vibe. It is a tag on the error report, not part of the URL.
  async function request(path, options = {}, feature) {
    const controller = new AbortController();                         // Lets us cancel a hung request
    const timer = setTimeout(() => controller.abort(), CONFIG.REQUEST_TIMEOUT_MS);
    let status = null;

    try {
      const res = await fetch(CONFIG.API_BASE_URL + path, {
        ...options,
        headers: { "Content-Type": "application/json", ...(options.headers || {}) },
        signal: controller.signal,
      });
      status = res.status;
      const data = await res.json().catch(() => ({}));                // Backend error bodies may not be JSON
      if (!res.ok) {
        const error = new Error(data.error || `Request failed (${res.status})`); // Uses Lambda's {error} message if present
        error.status = res.status;
        error.reason = "http";
        throw error;
      }
      // A 200 with the wrong JSON still renders the way it does today. Reporting it
      // does not change that path. The body itself is not sent to Sentry.
      if (!shapeOk(feature, data)) reportApiFailure(feature, "shape", res.status);
      return data;
    } catch (err) {
      const name = err && err.name;
      const failure = name === "AbortError" ? "timeout" : ((err && err.reason) || "network");
      const code = name === "AbortError" ? null : (err && typeof err.status === "number" ? err.status : status);
      reportApiFailure(feature, failure, code);
      if (name === "AbortError") throw new Error("The server took too long. Try again.", { cause: err });
      throw err;
    } finally {
      clearTimeout(timer);                                            // Always clean up the timeout
    }
  }

  // Feature 1+2: mood text (+ taste profile) → songs. Backend also logs the mood for the weekly vibe.
  function recommend(mood) {
    const profile = Storage.getProfile();
    if (CONFIG.MOCK.recommend) return Mock.recommend(mood, profile);
    return request("/recommend", {
      method: "POST",
      body: JSON.stringify({ userId: Storage.getUserId(), mood, profile }),
    }, "recommend");
  }

  // Feature 4: chat turn → bot reply + updated taste profile
  function sendChat(message, history) {
    const profile = Storage.getProfile();
    const recent = history.slice(-CONFIG.CHAT_HISTORY_LIMIT);          // Trim history to control Bedrock cost
    if (CONFIG.MOCK.chat) return Mock.chat(message, recent, profile);
    return request("/chat", {
      method: "POST",
      body: JSON.stringify({ userId: Storage.getUserId(), message, history: recent, profile }),
    }, "chat");
  }

  // Feature 3: this user's last 7 days of mood searches
  function getVibe() {
    if (CONFIG.MOCK.vibe) return Mock.vibe();
    return request("/vibe?userId=" + encodeURIComponent(Storage.getUserId()), { method: "GET" }, "vibe");
  }

  return { recommend, sendChat, getVibe };
})();
