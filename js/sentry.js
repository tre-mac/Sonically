// ===== sentry.js — optional client-side error reporting =====
//
// The Sentry browser SDK is loaded from its CDN only when ALL of these are true:
//   1. CONFIG.SENTRY_DSN is a real DSN (empty by default — nothing is loaded)
//   2. The page is not opened from localhost, 127.0.0.1, or file://
// If the CDN script fails, or init throws, the rest of the site keeps working.
// Chat text, mood text, replies, the taste profile, and the anonymous user id
// are never attached to an event. See the README for how to turn this on.

const SentryClient = (() => {
  // Errors-only bundle (no tracing, no session replay). Pinned so a CDN change
  // cannot swap the script out from under the page. Integrity matches Sentry's
  // published 11.23.0 bundle.
  const SDK_SRC = "https://browser.sentry-cdn.com/11.23.0/bundle.min.js";
  const SDK_INTEGRITY = "sha384-MtzG1gXhWq9kOAjItv8+pCbKKAtbSp5/ufU9l+9ZqWgt7T584e4fv3vhon1PJ1Py";
  const MAX_QUEUED = 20;

  const FEATURES = ["recommend", "chat", "vibe", "billboard", "underground"];
  const FAILURES = ["timeout", "http", "network", "shape"];
  // Keys whose values are user content or identifiers. Matched exactly, lowercased.
  const SENSITIVE_KEYS = {
    mood: true,
    message: true,
    history: true,
    reply: true,
    profile: true,
    userid: true,
    user_id: true,
    text: true,
    query: true,
    body: true,
    request_body: true,
    response_body: true,
    cookies: true,
    cookie: true,
    authorization: true,
    email: true,
    ip_address: true,
    password: true,
    token: true,
    secret: true,
    arguments: true,
  };

  let active = false;   // True only after the DSN and host checks pass
  let ready = false;    // True after the SDK has initialized
  let listenersOn = false;
  const queued = [];

  function readDsn() {
    try {
      if (typeof CONFIG === "undefined" || !CONFIG) return "";
      const dsn = String(CONFIG.SENTRY_DSN || "").trim().replace(/\/$/, "");
      // Public Sentry DSN shape: https://<key>@<host>/<project id>
      if (!/^https:\/\/[^@/\s]+@[^/\s]+\/\d+$/.test(dsn)) return "";
      return dsn;
    } catch {
      return "";
    }
  }

  // Local development and the smoke test must never contact Sentry.
  function isLocalPage() {
    try {
      if (String(location.protocol || "") === "file:") return true;
      const host = String(location.hostname || "").replace(/^\[|\]$/g, "").toLowerCase();
      return host === "localhost" || host === "127.0.0.1" || host === "::1";
    } catch {
      return true;
    }
  }

  function reportingEnabled() {
    return Boolean(readDsn()) && !isLocalPage();
  }

  function sampleRate() {
    try {
      const value = Number(CONFIG.SENTRY_SAMPLE_RATE);
      if (!Number.isFinite(value)) return 1;
      if (value < 0) return 0;
      if (value > 1) return 1;
      return value;
    } catch {
      return 1;
    }
  }

  function environmentName() {
    try {
      const value = String(CONFIG.SENTRY_ENVIRONMENT || "").trim();
      if (/^[A-Za-z0-9._-]{1,32}$/.test(value)) return value;
    } catch { /* fall through */ }
    return "production";
  }

  function releaseName() {
    try {
      const value = String(CONFIG.SENTRY_RELEASE || "").trim();
      if (/^[A-Za-z0-9._-]{1,64}$/.test(value)) return value;
    } catch { /* fall through */ }
    return "";
  }

  // Drop query strings, fragments, and ids. Used on URLs and free-text fields.
  function redactText(text) {
    const value = String(text === null || text === undefined ? "" : text);
    if (/"?(?:mood|message|history|reply|profile|userId|user_id)"?\s*:/i.test(value)) return "[redacted]";
    return value
      .replace(/([?&#])(userId|mood|message|q|query)=[^&#\s]*/gi, "$1$2=[redacted]")
      .replace(/\buserId=[^\s&#]*/gi, "userId=[redacted]")
      .replace(/\b[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\b/gi, "[id]");
  }

  function stripUrl(raw) {
    const value = String(raw || "");
    if (!value) return "";
    try {
      const base = location && location.href ? location.href : "https://sonically.invalid/";
      const parsed = new URL(value, base);
      parsed.search = "";
      parsed.hash = "";
      parsed.username = "";
      parsed.password = "";
      const path = parsed.pathname || "/";
      if (parsed.origin && parsed.origin !== "null") return redactText(parsed.origin + path);
      return redactText(path);
    } catch {
      return redactText(value.split("#")[0].split("?")[0]);
    }
  }

  function isSensitiveKey(key) {
    return SENSITIVE_KEYS[String(key || "").toLowerCase()] === true;
  }

  function scrubData(value, depth) {
    if (depth > 4) return "[truncated]";
    if (Array.isArray(value)) {
      return value.slice(0, 20).map((item) => scrubData(item, depth + 1));
    }
    if (!value || typeof value !== "object") {
      return typeof value === "string" ? redactText(value) : value;
    }
    const next = {};
    Object.keys(value).forEach((key) => {
      if (isSensitiveKey(key)) {
        next[key] = "[redacted]";
        return;
      }
      next[key] = scrubData(value[key], depth + 1);
    });
    return next;
  }

  function scrubDomMessage(message) {
    const stripped = String(message)
      .replace(/\bdata-mood=(?:"[^"]*"|'[^']*'|[^\s\]]+)/gi, "")
      .replace(/\bvalue=(?:"[^"]*"|'[^']*'|[^\s\]]+)/gi, "");
    return redactText(stripped);
  }

  function scrubHttpData(data) {
    const next = {};
    if (data && data.url) next.url = stripUrl(data.url);
    if (data && data.method) next.method = String(data.method).slice(0, 12);
    if (data && typeof data.status_code === "number") next.status_code = data.status_code;
    if (data && typeof data.request_body_size === "number") next.request_body_size = data.request_body_size;
    if (data && typeof data.response_body_size === "number") next.response_body_size = data.response_body_size;
    return next;
  }

  // Runs for every breadcrumb the SDK wants to keep. Returning null drops it.
  function scrubBreadcrumb(breadcrumb) {
    if (!breadcrumb || typeof breadcrumb !== "object") return null;
    const category = String(breadcrumb.category || "");
    // Console arguments and keystrokes are the two easy ways user text leaks.
    if (category === "console" || category === "ui.input") return null;
    if (typeof breadcrumb.message === "string") {
      breadcrumb.message = category.indexOf("ui.") === 0
        ? scrubDomMessage(breadcrumb.message)
        : redactText(breadcrumb.message);
    }
    if (category === "fetch" || category === "xhr") {
      breadcrumb.data = scrubHttpData(breadcrumb.data || {});
    } else if (category === "navigation" && breadcrumb.data) {
      breadcrumb.data = {
        from: stripUrl(breadcrumb.data.from || ""),
        to: stripUrl(breadcrumb.data.to || ""),
      };
    } else if (breadcrumb.data && typeof breadcrumb.data === "object") {
      breadcrumb.data = scrubData(breadcrumb.data, 0);
    }
    return breadcrumb;
  }

  function scrubEvent(event) {
    if (!event || typeof event !== "object") return null;
    delete event.user;
    delete event.spans;
    if (event.request) {
      const url = typeof event.request.url === "string" ? stripUrl(event.request.url) : "";
      event.request = url ? { url: url } : {};
    }
    if (Array.isArray(event.breadcrumbs)) {
      event.breadcrumbs = event.breadcrumbs.map(scrubBreadcrumb).filter(Boolean);
    } else if (event.breadcrumbs && Array.isArray(event.breadcrumbs.values)) {
      event.breadcrumbs.values = event.breadcrumbs.values.map(scrubBreadcrumb).filter(Boolean);
    } else if (event.breadcrumbs) {
      delete event.breadcrumbs;
    }
    if (event.exception && Array.isArray(event.exception.values)) {
      event.exception.values.forEach((value) => {
        if (!value) return;
        if (typeof value.value === "string") value.value = redactText(value.value);
        const frames = value.stacktrace && value.stacktrace.frames;
        if (!Array.isArray(frames)) return;
        frames.forEach((frame) => {
          if (!frame) return;
          if (frame.filename) frame.filename = stripUrl(String(frame.filename));
          if (typeof frame.function === "string") frame.function = redactText(frame.function);
          delete frame.vars;
        });
      });
    }
    if (typeof event.message === "string") event.message = redactText(event.message);
    if (event.logentry) {
      if (typeof event.logentry.message === "string") event.logentry.message = redactText(event.logentry.message);
      delete event.logentry.params;
    }
    if (event.extra) event.extra = scrubData(event.extra, 0);
    if (event.contexts) event.contexts = scrubData(event.contexts, 0);
    return event;
  }

  function cleanError(error) {
    const name = error && typeof error.name === "string" ? error.name.slice(0, 80) : "Error";
    const rawMessage = error && typeof error.message === "string" ? error.message : "";
    const cleaned = new Error(redactText(rawMessage) || "Error");
    cleaned.name = redactText(name) || "Error";
    if (error && typeof error.stack === "string") cleaned.stack = redactText(error.stack);
    return cleaned;
  }

  function sanitizeDetails(details) {
    const source = details && (details.source === "live" || details.source === "snapshot") ? details.source : "";
    const status = details && Number.isInteger(details.status) && details.status >= 100 && details.status <= 599
      ? details.status
      : null;
    return {
      feature: details && FEATURES.indexOf(details.feature) !== -1 ? details.feature : "unknown",
      failure: details && FAILURES.indexOf(details.failure) !== -1 ? details.failure : "network",
      source: source,
      status: status,
    };
  }

  function enqueue(item) {
    if (queued.length >= MAX_QUEUED) return;
    queued.push(item);
  }

  function sendException(error, mechanism) {
    const sdk = globalThis.Sentry;
    if (!sdk || typeof sdk.withScope !== "function") return;
    sdk.withScope((scope) => {
      scope.setTag("mechanism", mechanism === "rejection" ? "rejection" : "error");
      sdk.captureException(error);
    });
  }

  function sendApiFailure(details) {
    const sdk = globalThis.Sentry;
    if (!sdk || typeof sdk.withScope !== "function") return;
    sdk.withScope((scope) => {
      scope.setTag("feature", details.feature);
      scope.setTag("failure", details.failure);
      if (details.source) scope.setTag("source", details.source);
      if (details.status !== null) scope.setTag("http_status", String(details.status));
      scope.setFingerprint([
        "sonically",
        details.feature,
        details.failure,
        details.source || "api",
        String(details.status === null ? "none" : details.status),
      ]);
      sdk.captureMessage(details.feature + " request failed", "error");
    });
  }

  function flush() {
    const pending = queued.splice(0, queued.length);
    pending.forEach((item) => {
      try {
        if (item.type === "api") sendApiFailure(item.details);
        else sendException(item.error, item.mechanism);
      } catch { /* already initialized; a send failure is not a page failure */ }
    });
  }

  function giveUp() {
    active = false;
    ready = false;
    queued.length = 0;
    if (listenersOn) {
      window.removeEventListener("error", onWindowError);
      window.removeEventListener("unhandledrejection", onUnhandledRejection);
      listenersOn = false;
    }
  }

  function onWindowError(event) {
    if (!active) return;
    const filename = event && event.filename ? String(event.filename) : "";
    if (filename.indexOf("browser.sentry-cdn.com") !== -1) return;
    const error = event && event.error instanceof Error
      ? event.error
      : new Error((event && event.message) || "Uncaught error");
    rememberException(error, "error");
  }

  function onUnhandledRejection(event) {
    if (!active) return;
    // Non-Error reasons are dropped on purpose: a rejected string may be chat
    // or mood text, and stringifying an object can pull in a request body.
    const reason = event && event.reason;
    const error = reason instanceof Error ? reason : new Error("Unhandled rejection");
    rememberException(error, "rejection");
  }

  function rememberException(error, mechanism) {
    if (!active) return;
    try {
      const cleaned = cleanError(error);
      if (!ready) {
        enqueue({ type: "exception", error: cleaned, mechanism: mechanism });
        return;
      }
      sendException(cleaned, mechanism);
    } catch { /* ignore */ }
  }

  function installListeners() {
    window.addEventListener("error", onWindowError);
    window.addEventListener("unhandledrejection", onUnhandledRejection);
    listenersOn = true;
  }

  function onSdkLoad() {
    try {
      const sdk = globalThis.Sentry;
      if (!sdk || typeof sdk.init !== "function") {
        giveUp();
        return;
      }
      const release = releaseName();
      const options = {
        dsn: readDsn(),
        environment: environmentName(),
        sampleRate: sampleRate(),
        maxBreadcrumbs: 50,
        // v11 collects IP, cookies, headers, query strings, and bodies unless
        // each category is turned off. sendDefaultPii is not in this bundle.
        dataCollection: {
          userInfo: false,
          cookies: false,
          httpHeaders: false,
          httpBodies: [],
          urlQueryParams: false,
          genAI: { inputs: false, outputs: false },
          mcp: { inputs: false, outputs: false },
          databaseQueryData: false,
          queues: false,
          graphQL: { document: false, variables: false },
          stackFrameVariables: false,
        },
        integrations(list) {
          try {
            // Console breadcrumbs store log arguments. GlobalHandlers and
            // BrowserApiErrors are replaced by the listeners below: they drop
            // a rejected string instead of sending it, and they do not wrap
            // timers or event listeners.
            return list.filter((integration) => {
              if (!integration) return false;
              return integration.name !== "Console"
                && integration.name !== "GlobalHandlers"
                && integration.name !== "BrowserApiErrors";
            });
          } catch {
            return list;
          }
        },
        beforeBreadcrumb(breadcrumb) {
          try { return scrubBreadcrumb(breadcrumb); } catch { return null; }
        },
        beforeSend(event) {
          try { return scrubEvent(event); } catch { return null; }
        },
      };
      if (release) options.release = release;
      sdk.init(options);
      // Listeners stay on. The SDK's own handlers are not registered, so a
      // rejected string is never copied into an event.
      ready = true;
      flush();
    } catch {
      giveUp();
    }
  }

  function loadSdk() {
    try {
      const parent = document.head || document.documentElement;
      if (!parent) {
        giveUp();
        return;
      }
      const script = document.createElement("script");
      script.src = SDK_SRC;
      script.integrity = SDK_INTEGRITY;
      script.crossOrigin = "anonymous";
      script.async = true;
      script.onload = onSdkLoad;
      script.onerror = giveUp;
      parent.appendChild(script);
    } catch {
      giveUp();
    }
  }

  function init() {
    if (active || ready) return;
    if (!reportingEnabled()) return;
    active = true;
    installListeners();
    loadSdk();
  }

  // Called for a failed recommend / chat / vibe / chart request.
  // Only the allowlisted fields above are kept; anything else the caller
  // passes (a path, a body, an error message) is ignored.
  function captureApiFailure(details) {
    if (!active) return;
    try {
      const safe = sanitizeDetails(details);
      if (!ready) {
        enqueue({ type: "api", details: safe });
        return;
      }
      sendApiFailure(safe);
    } catch { /* reporting must never break the request the UI is handling */ }
  }

  return { init, captureApiFailure };
})();

globalThis.SentryClient = SentryClient;

try {
  SentryClient.init();
} catch { /* the page still runs when reporting cannot start */ }
