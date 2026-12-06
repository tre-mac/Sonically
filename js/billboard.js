// ===== billboard.js — Billboard Top 10 under the weekly vibe chart =====
//
// Billboard has no public API and does not allow the browser to fetch
// billboard.com (the response is locked to their own origin). The charts are
// scraped by scripts/fetch_billboard.py. A weekly GitHub Action publishes the
// JSON on the `billboard-data` branch, which raw.githubusercontent.com serves
// with CORS open. The copy committed in this repo is the fallback when that
// fetch fails, so the section shows a message instead of an empty box.

const Billboard = (() => {
  // main is pull-request protected, so the scheduled job cannot commit there.
  // It updates this branch instead. raw.githubusercontent.com sends
  // Access-Control-Allow-Origin: *.
  const LIVE_URL = "https://raw.githubusercontent.com/tre-mac/Sonically/billboard-data/data/billboard-top10.json";
  const SNAPSHOT_URL = "data/billboard-top10.json";
  const CHART_KEYS = ["hot-100", "rap", "pop", "country"];

  let charts = null;
  let activeKey = "hot-100";

  const list = () => document.getElementById("billboard-list");
  const meta = () => document.getElementById("billboard-meta");
  const tabs = () => [...document.querySelectorAll(".billboard-tab")];

  function showMessage(text, isError) {
    meta().textContent = "";
    const message = document.createElement("p");
    message.className = isError ? "billboard-message error" : "billboard-message";
    message.textContent = text;
    list().replaceChildren(message);
  }

  function setTabsEnabled(enabled) {
    tabs().forEach((tab) => {
      tab.disabled = !enabled;
    });
  }

  // "2026-12-05" is a chart date, not a UTC instant. Parsing it with
  // new Date(iso) shifts it back a day in US timezones.
  function formatWeek(iso) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(iso || "")) return "";
    const [year, month, day] = iso.split("-").map(Number);
    const formatted = new Intl.DateTimeFormat("en-US", {
      month: "long",
      day: "numeric",
      year: "numeric",
      timeZone: "UTC",
    }).format(new Date(Date.UTC(year, month - 1, day)));
    return `Week of ${formatted}`;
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

  function renderMeta(chart) {
    meta().replaceChildren();
    const week = formatWeek(chart.date);
    let nameNode;
    let chartUrl = "";
    try {
      const parsed = new URL(chart.url);
      if (parsed.protocol === "https:" && parsed.hostname === "www.billboard.com") {
        chartUrl = parsed.href;
      }
    } catch {
      chartUrl = "";
    }
    if (chartUrl) {
      const link = document.createElement("a");
      link.href = chartUrl;
      link.target = "_blank";
      link.rel = "noopener noreferrer";
      link.textContent = chart.name || "Billboard";
      nameNode = link;
    } else {
      nameNode = document.createTextNode(chart.name || "Billboard");
    }
    meta().append(nameNode);
    if (week) meta().append(document.createTextNode(` · ${week}`));
  }

  function renderActive() {
    const chart = charts && charts[activeKey];
    tabs().forEach((tab) => {
      const selected = tab.dataset.chart === activeKey;
      tab.classList.toggle("is-active", selected);
      tab.setAttribute("aria-selected", selected ? "true" : "false");
      tab.tabIndex = selected ? 0 : -1;
    });
    const panel = list();
    const selectedTab = document.getElementById(`billboard-tab-${activeKey}`);
    if (selectedTab) panel.setAttribute("aria-labelledby", selectedTab.id);

    if (!chart || !Array.isArray(chart.songs) || chart.songs.length === 0) {
      showMessage("This chart isn't available right now.", true);
      return;
    }
    renderMeta(chart);
    const songs = chart.songs
      .filter((song) => song && song.title && song.artist)
      .slice()
      .sort((a, b) => a.rank - b.rank)
      .slice(0, 10);
    if (songs.length === 0) {
      showMessage("This chart isn't available right now.", true);
      return;
    }
    panel.replaceChildren(...songs.map(createRow));
  }

  function payloadOk(data) {
    return !!(data && data.charts && CHART_KEYS.every((key) => {
      const chart = data.charts[key];
      return chart && Array.isArray(chart.songs) && chart.songs.some((song) => song && song.title && song.artist);
    }));
  }

  // source is "live" or "snapshot". A failure is reported and then ignored, so the
  // other copy can still fill the section. Nothing about the songs is sent.
  function reportLoadFailure(source, failure, status) {
    try {
      const client = globalThis.SentryClient;
      if (!client || typeof client.captureApiFailure !== "function") return;
      client.captureApiFailure({ feature: "billboard", failure: failure, status: status, source: source });
    } catch { /* the chart fallback does not depend on reporting */ }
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

  function applyPayload(data) {
    charts = data.charts;
    setTabsEnabled(true);
    renderActive();
  }

  async function load() {
    setTabsEnabled(false);
    showMessage("Loading Billboard charts…", false);

    const snapshotPromise = fetchPayload(SNAPSHOT_URL, "snapshot");
    const livePromise = fetchPayload(LIVE_URL, "live");

    const snapshot = await snapshotPromise;
    if (snapshot) applyPayload(snapshot);

    // The branch copy is newer once the weekly job has run. ISO timestamps
    // sort correctly, so a failed or older response leaves the snapshot up.
    const live = await livePromise;
    if (live && (!snapshot || (live.fetchedAt || "") > (snapshot.fetchedAt || ""))) {
      applyPayload(live);
    } else if (!snapshot) {
      setTabsEnabled(false);
      showMessage("Billboard charts couldn't be loaded right now. Refresh the page to try again.", true);
    }
  }

  function selectTab(key) {
    if (!charts || !charts[key]) return;
    activeKey = key;
    renderActive();
  }

  function init() {
    const tablist = document.querySelector(".billboard-tabs");
    if (!tablist) return;

    tablist.addEventListener("click", (event) => {
      const tab = event.target.closest(".billboard-tab");
      if (!tab || tab.disabled) return;
      selectTab(tab.dataset.chart);
    });

    tablist.addEventListener("keydown", (event) => {
      if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
      const buttons = tabs().filter((tab) => !tab.disabled);
      const index = buttons.indexOf(document.activeElement);
      if (index < 0) return;
      event.preventDefault();
      const direction = event.key === "ArrowRight" ? 1 : buttons.length - 1;
      const next = buttons[(index + direction) % buttons.length];
      next.focus();
      selectTab(next.dataset.chart);
    });

    load();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }

  return { init, load };
})();
