// ===== spotify.js — open.spotify.com URL for any song on the page =====
// Exact track links stored by the fetch scripts win. Anything else becomes a
// search for the title and artist, which still opens Spotify in the browser.

function spotifyHref(song) {
  const raw = song && song.spotifyUrl;
  try {
    const parsed = new URL(raw);
    const host = parsed.hostname;
    if (parsed.protocol === "https:" && (host === "open.spotify.com" || host === "play.spotify.com")) {
      return parsed.href;
    }
  } catch {
    // Missing or non-Spotify URL. Fall through to search.
  }
  const query = `${(song && song.title) || ""} ${(song && song.artist) || ""}`.trim();
  return "https://open.spotify.com/search/" + encodeURIComponent(query);
}
