// ===== api.js — the ONLY file that talks to the backend =====
// If an endpoint changes, update it here and in docs/api-contract.md. Nothing else should call fetch().

const Api = (() => {
  const MAX_SONGS = 20;                                                // Upper bound on cards from one search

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
    if (feature === "recommend") return normalizeRecommend(data) !== null;
    if (feature === "chat") return Boolean(data) && typeof data.reply === "string";
    return true;
  }

  // A non-proxy API Gateway integration returns the Lambda's own {statusCode, body} object
  // with HTTP 200. Unwrap it so the rest of the code sees the same thing a proxy integration gives.
  function unwrapLambda(data) {
    if (!data || typeof data !== "object" || typeof data.statusCode !== "number" || !("body" in data)) {
      return { status: null, data };
    }
    let body = data.body;
    if (typeof body === "string") {
      try { body = JSON.parse(body); } catch { /* plain-text body: keep the string */ }
    }
    return { status: data.statusCode, data: body };
  }

  // Shared request helper: adds JSON headers, a timeout, and turns HTTP errors into thrown Errors.
  // `url` is the full endpoint URL. `feature` is recommend or chat: a tag on the error report, not part of the URL.
  async function request(url, options = {}, feature, timeoutMs = CONFIG.REQUEST_TIMEOUT_MS) {
    const controller = new AbortController();                         // Lets us cancel a hung request
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    let status = null;

    try {
      const res = await fetch(url, {
        ...options,
        headers: { "Content-Type": "application/json", ...(options.headers || {}) },
        signal: controller.signal,
      });
      status = res.status;
      const raw = await res.json().catch(() => ({}));                 // Backend error bodies may not be JSON
      const inner = unwrapLambda(raw);
      const data = inner.data;
      const failedStatus = !res.ok ? res.status : (inner.status !== null && inner.status >= 400 ? inner.status : null);
      if (failedStatus !== null) {
        const message = data && typeof data.error === "string" ? data.error : `Request failed (${failedStatus})`;
        const error = new Error(message);                              // Uses Lambda's {error} message if present
        error.status = failedStatus;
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

  // ===== /recommend response handling =====
  // The Recommend Lambda searches the Bedrock knowledge base. It can reply in the contract shape
  // ({ moodTag, songs }), or pass back what Bedrock generated. Generated text is read from the
  // response shapes Bedrock uses for every model family, so this does not depend on which model
  // the knowledge base is configured with. The text is then read as JSON, or as a song list.

  const str = (v) => (typeof v === "string" ? v.trim() : "");

  // Joins the text parts of a content array: [{ text: "..." }, ...]
  function joinTextParts(parts) {
    if (!Array.isArray(parts)) return "";
    return parts.map((p) => (typeof p === "string" ? p : str(p && p.text))).join("\n").trim();
  }

  // Pulls the generated text out of a Bedrock (or Lambda-wrapped) response. "" if there is none.
  function generatedText(data) {
    if (typeof data === "string") return data;
    if (!data || typeof data !== "object") return "";
    const out = data.output;
    if (typeof out === "string") return out;
    if (out && typeof out.text === "string") return out.text;              // RetrieveAndGenerate
    if (out && out.message) return joinTextParts(out.message.content);     // Converse (any model)

    // Common names for a Lambda that returns { <key>: "generated text" }
    for (const key of ["answer", "text", "completion", "generation", "outputText", "response", "result", "message"]) {
      if (typeof data[key] === "string") return data[key];
    }
    // Raw InvokeModel bodies, which differ by model provider
    const first = (list) => (Array.isArray(list) && list.length ? list[0] : null);
    const choice = first(data.choices);                                     // OpenAI-compatible models
    if (choice) return str(choice.message && choice.message.content) || str(choice.text);
    const result = first(data.results);
    if (result) return str(result.outputText) || str(result.text);
    const output = first(data.outputs);
    if (output) return str(output.text);
    const generation = first(data.generations);
    if (generation) return str(generation.text);
    return joinTextParts(data.content);
  }

  // Finds the first JSON object or array in a block of text (models often wrap it in prose or ``` fences).
  function parseJsonLoose(text) {
    const cleaned = text.replace(/```[a-z]*\s*/gi, "").trim();
    try { return JSON.parse(cleaned); } catch { /* look for an embedded block below */ }
    for (const [open, close] of [["{", "}"], ["[", "]"]]) {
      const start = cleaned.indexOf(open);
      const end = cleaned.lastIndexOf(close);
      if (start === -1 || end <= start) continue;
      try { return JSON.parse(cleaned.slice(start, end + 1)); } catch { /* try the other bracket type */ }
    }
    return null;
  }

  // The song array inside a parsed JSON value, or null.
  function songArray(value) {
    if (Array.isArray(value)) return value;
    if (!value || typeof value !== "object") return null;
    for (const key of ["songs", "recommendations", "tracks", "results"]) {
      if (Array.isArray(value[key])) return value[key];
    }
    return null;
  }

  // Reads one list line such as:  1. **"Song Title"** by Artist Name - why it fits
  function songFromLine(line) {
    const marked = /^\s*(?:[-*•]|\d+[.)])\s+/.test(line);                   // Bullet or numbered item
    const plain = line.replace(/^\s*(?:[-*•]|\d+[.)])\s+/, "").replace(/\*\*|__/g, "").trim();
    const quoted = /^["“]/.test(plain);
    if (!marked && !quoted) return null;                                    // Skip prose sentences
    const m = plain.match(/^["“]?(.+?)["”]?\s+(?:by|[-–—])\s+(.+)$/i);
    if (!m) return null;
    const rest = m[2].split(/\s+[-–—:]\s+|:\s+|\s+\(/);
    const reason = rest.slice(1).join(" - ").replace(/\)\s*$/, "").trim();
    return { title: m[1].trim(), artist: rest[0].trim(), reason };
  }

  // Normalizes one song from whatever field names the model chose. Null if there is no title.
  function cleanSong(item) {
    if (typeof item === "string") return songFromLine(/^["“]/.test(item) ? item : `- ${item}`);
    if (!item || typeof item !== "object") return null;
    const title = str(item.title) || str(item.song) || str(item.name) || str(item.track);
    if (!title) return null;
    const artist = Array.isArray(item.artists)
      ? item.artists.map((a) => str(a && typeof a === "object" ? a.name : a)).filter(Boolean).join(", ")
      : str(item.artist) || str(item.artists) || str(item.by);
    const song = { title, artist };
    const reason = str(item.reason) || str(item.why) || str(item.description);
    if (reason) song.reason = reason;
    if (str(item.albumArt)) song.albumArt = str(item.albumArt);
    if (str(item.spotifyUrl)) song.spotifyUrl = str(item.spotifyUrl);     // results.js still checks it is Spotify
    return song;
  }

  // Turns any /recommend response into { moodTag, songs }. Null if no song list can be found.
  function normalizeRecommend(data) {
    const clean = (list) => list.map(cleanSong).filter(Boolean).slice(0, MAX_SONGS);
    const result = (songs, moodTag) => (moodTag ? { moodTag, songs } : { songs });
    const moodTag = data && typeof data === "object" ? str(data.moodTag) : "";

    // Contract shape. An empty array is a valid "nothing matched" answer.
    const direct = songArray(data);
    if (direct && (direct.length === 0 || clean(direct).length > 0)) return result(clean(direct), moodTag);

    // Generated text: JSON first, then a plain-text list
    const text = generatedText(data);
    if (!text) return direct ? result([], moodTag) : null;
    const json = parseJsonLoose(text);
    const list = songArray(json);
    if (list) return result(clean(list), moodTag || (json && typeof json === "object" ? str(json.moodTag) : ""));
    const lines = clean(text.split(/\r?\n/).map(songFromLine).filter(Boolean));
    return lines.length ? result(lines, moodTag) : null;
  }

  // Features 1+2: mood text (+ taste profile) → Recommend Lambda (function URL) → Bedrock knowledge base → songs.
  async function recommend(mood) {
    const profile = Storage.getProfile();
    if (CONFIG.MOCK.recommend) return Mock.recommend(mood, profile);
    const url = CONFIG.RECOMMEND_URL || CONFIG.API_BASE_URL + "/recommend";
    const data = await request(url, {
      method: "POST",
      body: JSON.stringify({ userId: Storage.getUserId(), mood, profile }),
    }, "recommend", CONFIG.RECOMMEND_TIMEOUT_MS || CONFIG.REQUEST_TIMEOUT_MS);
    return normalizeRecommend(data) || { songs: [] };                       // Unreadable → "No songs found"
  }

  // Feature 4: chat turn → bot reply + updated taste profile
  function sendChat(message, history) {
    const profile = Storage.getProfile();
    const recent = history.slice(-CONFIG.CHAT_HISTORY_LIMIT);          // Trim history to control Bedrock cost
    if (CONFIG.MOCK.chat) return Mock.chat(message, recent, profile);
    return request(CONFIG.API_BASE_URL + "/chat", {
      method: "POST",
      body: JSON.stringify({ userId: Storage.getUserId(), message, history: recent, profile }),
    }, "chat");
  }

  return { recommend, sendChat, normalizeRecommend };
})();
