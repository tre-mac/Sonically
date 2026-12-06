// ===== underground.js — top 5 rising underground hip-hop songs =====
//
// Spotify's Fresh Finds Hip-Hop playlist is scraped by
// scripts/fetch_underground.py. The weekly job publishes the JSON on the
// billboard-data branch. This page reads that copy, then the committed file.

const Underground = (() => {
  const LIVE_URL = "https://raw.githubusercontent.com/tre-mac/Sonically/billboard-data/data/underground-top5.json";
  const SNAPSHOT_URL = "data/underground-top5.json";

  let songs = null;

  const list = () => document.getElementById("underground-list");
  const meta = () => document.getElementById("underground-meta");

  function showMessage(text, isError) {
    meta().textContent = "";
    const message = document.createElement("p");
    message.className = isError ? "underground-message error" : "underground-message";
    message.textContent = text;
    list().replaceChildren(message);
  }

  function coverUrl(url) {
    try {
      const parsed = new URL(url);
      if (parsed.protocol !== "https:") return "";
      return parsed.href;
    } catch {
      return "";
    }
  }

  function placeholderArt() {
    const box = document.createElement("div");
    box.className = "billboard-art billboard-art-placeholder";
    box.textContent = "♪";
    box.setAttribute("aria-hidden", "true");
    return box;
  }

  function createRow(song) {
    const row = document.createElement("a");
    row.className = "billboard-row";
    row.href = spotifyHref(song);
    row.target = "_blank";
    row.rel = "noopener noreferrer";

    const rank = document.createElement("span");
    rank.className = "billboard-rank";
    rank.textContent = String(song.rank);

    const imageUrl = coverUrl(song.image);
    let art;
    if (imageUrl) {
      art = document.createElement("img");
      art.className = "billboard-art";
      art.src = imageUrl;
      art.alt = "";
      art.setAttribute("aria-hidden", "true");
      art.addEventListener("error", () => {
        art.replaceWith(placeholderArt());
      });
    } else {
      art = placeholderArt();
    }

    const info = document.createElement("div");
    const title = document.createElement("p");
    title.className = "billboard-title";
    title.textContent = song.title;
    const artist = document.createElement("p");
    artist.className = "billboard-artist";
    artist.textContent = song.artist;
    info.append(title, artist);

    row.append(rank, art, info);
    return row;
  }

  function renderMeta(data) {
    meta().replaceChildren();
    let sourceUrl = "";
    try {
      const parsed = new URL(data.sourceUrl);
      if (parsed.protocol === "https:" && parsed.hostname === "open.spotify.com") {
        sourceUrl = parsed.href;
      }
    } catch {
      sourceUrl = "";
    }
    const label = data.source || "Spotify Fresh Finds Hip-Hop";
    if (sourceUrl) {
      const link = document.createElement("a");
      link.href = sourceUrl;
      link.target = "_blank";
      link.rel = "noopener noreferrer";
      link.textContent = label;
      meta().append(link);
    } else {
      meta().append(document.createTextNode(label));
    }
  }

  function render(data) {
    const next = (data.songs || [])
      .filter((song) => song && song.title && song.artist)
      .slice()
      .sort((a, b) => a.rank - b.rank)
      .slice(0, 5);
    if (next.length === 0) {
      showMessage("Underground songs couldn't be loaded right now. Refresh the page to try again.", true);
      return;
    }
    songs = next;
    renderMeta(data);
    list().replaceChildren(...songs.map(createRow));
  }

  function payloadOk(data) {
    return !!(data && Array.isArray(data.songs) && data.songs.some((song) => song && song.title && song.artist));
  }

  // source is "live" or "snapshot". Reporting a failure does not change the fallback.
  function reportLoadFailure(source, failure, status) {
    try {
      const client = globalThis.SentryClient;
      if (!client || typeof client.captureApiFailure !== "function") return;
      client.captureApiFailure({ feature: "underground", failure: failure, status: status, source: source });
    } catch { /* the list still falls back to the other copy */ }
  }

  async function fetchPayload(url, source) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 8000);
    try {
      const response = await fetch(url, { cache: "no-cache", signal: controller.signal });
      if (!response.ok) {
        reportLoadFailure(source, "http", response.status);
        return null;
      }
      let data;
      try {
        data = await response.json();
      } catch (err) {
        reportLoadFailure(source, err && err.name === "AbortError" ? "timeout" : "shape", response.status);
        return null;
      }
      if (!payloadOk(data)) {
        reportLoadFailure(source, "shape", response.status);
        return null;
      }
      return data;
    } catch (err) {
      reportLoadFailure(source, err && err.name === "AbortError" ? "timeout" : "network", null);
      return null;
    } finally {
      clearTimeout(timer);
    }
  }

  async function load() {
    showMessage("Loading underground songs…", false);
    const snapshotPromise = fetchPayload(SNAPSHOT_URL, "snapshot");
    const livePromise = fetchPayload(LIVE_URL, "live");
    const snapshot = await snapshotPromise;
    if (snapshot) render(snapshot);
    const live = await livePromise;
    if (live && (!snapshot || (live.fetchedAt || "") > (snapshot.fetchedAt || ""))) {
      render(live);
    } else if (!snapshot) {
      showMessage("Underground songs couldn't be loaded right now. Refresh the page to try again.", true);
    }
  }

  function init() {
    if (!document.getElementById("underground-section")) return;
    load();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }

  return { init, load };
})();
