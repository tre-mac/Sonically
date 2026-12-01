"""Turn a title and artist into an open.spotify.com URL.

Exact track URLs come from the Spotify Web API search endpoint. That call
needs a client-credentials app, read from the environment:

  SPOTIFY_CLIENT_ID
  SPOTIFY_CLIENT_SECRET

Nothing is read from a file and nothing is printed. When either value is
missing, or a search does not confidently match, the result is a Spotify
search URL so the click still opens Spotify.
"""

import base64
import json
import os
import re
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

_TOKEN = None
_TOKEN_TRIED = False
_CACHE = {}
_ANNOUNCED = False


def search_url(title, artist):
    query = f"{title or ''} {artist or ''}".strip()
    return "https://open.spotify.com/search/" + urllib.parse.quote(query)


def _normalize(value):
    text = unicodedata.normalize("NFKD", value or "")
    text = "".join(char for char in text if not unicodedata.combining(char))
    return re.sub(r"[^a-z0-9]+", " ", text.lower()).strip()


def _primary_artist(artist):
    parts = re.split(r"\s+(?:featuring|feat\.?|ft\.?)\s+| & |,| x ", artist or "", maxsplit=1, flags=re.IGNORECASE)
    return parts[0].strip() or (artist or "")


def _token():
    global _TOKEN, _TOKEN_TRIED
    if _TOKEN_TRIED:
        return _TOKEN
    _TOKEN_TRIED = True
    client_id = os.environ.get("SPOTIFY_CLIENT_ID", "").strip()
    client_secret = os.environ.get("SPOTIFY_CLIENT_SECRET", "").strip()
    if not client_id or not client_secret:
        return None
    basic = base64.b64encode(f"{client_id}:{client_secret}".encode()).decode()
    body = urllib.parse.urlencode({"grant_type": "client_credentials"}).encode()
    request = urllib.request.Request(
        "https://accounts.spotify.com/api/token",
        data=body,
        headers={
            "Authorization": f"Basic {basic}",
            "Content-Type": "application/x-www-form-urlencoded",
        },
    )
    with urllib.request.urlopen(request, timeout=20) as response:
        payload = json.loads(response.read().decode())
    _TOKEN = payload.get("access_token") or None
    return _TOKEN


def _confident(track, title, artist):
    found = _normalize(track.get("name"))
    wanted = _normalize(title)
    if not found or not wanted:
        return False
    if found != wanted and wanted not in found and found not in wanted:
        return False
    artist_names = " ".join(_normalize(person.get("name")) for person in track.get("artists") or [])
    stop = {"feat", "featuring", "ft", "and", "the", "with"}
    tokens = [token for token in _normalize(artist).split() if token not in stop and len(token) > 1]
    if not tokens:
        return True
    return any(token in artist_names for token in tokens[:3])


def _api_search(title, artist):
    token = _token()
    if not token:
        return None
    query = f"track:{title} artist:{_primary_artist(artist)}"
    url = "https://api.spotify.com/v1/search?" + urllib.parse.urlencode({
        "q": query,
        "type": "track",
        "limit": 5,
    })
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(request, timeout=20) as response:
        payload = json.loads(response.read().decode())
    for track in (payload.get("tracks") or {}).get("items") or []:
        if _confident(track, title, artist) and track.get("id"):
            return f"https://open.spotify.com/track/{track['id']}"
    return None


def resolve_track_url(title, artist):
    """Return an https://open.spotify.com URL. Never raises."""
    global _ANNOUNCED
    key = (_normalize(title), _normalize(artist))
    if key in _CACHE:
        return _CACHE[key]
    exact = None
    try:
        if _token() is None and not _ANNOUNCED:
            print("Spotify credentials not set (SPOTIFY_CLIENT_ID, SPOTIFY_CLIENT_SECRET); using search links.")
            _ANNOUNCED = True
        exact = _api_search(title, artist)
    except (urllib.error.URLError, TimeoutError, OSError, ValueError, KeyError) as error:
        print(f"Spotify search failed for {title!r}: {error}")
    url = exact or search_url(title, artist)
    _CACHE[key] = url
    return url


def attach_spotify_urls(songs):
    for song in songs:
        song["spotifyUrl"] = resolve_track_url(song.get("title"), song.get("artist"))
    return songs
