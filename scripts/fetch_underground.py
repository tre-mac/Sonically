#!/usr/bin/env python3
"""Fetch the top 5 tracks on Spotify's Fresh Finds Hip-Hop playlist.

That playlist is Spotify's editorial list of new hip-hop from independent
artists and labels, the tracks the underground scene is pushing before they
hit the big charts. The public embed page includes each track's Spotify id,
so the links are exact track URLs with no API key. Cover art comes from
Spotify's public oEmbed endpoint.

Writes data/underground-top5.json. The weekly GitHub Action publishes it on
the billboard-data branch next to the Billboard file.
"""

import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

PLAYLIST_ID = "37i9dQZF1DWW4igXXl2Qkp"
PLAYLIST_URL = f"https://open.spotify.com/playlist/{PLAYLIST_ID}"
EMBED_URL = f"https://open.spotify.com/embed/playlist/{PLAYLIST_ID}"
TOP_COUNT = 5
USER_AGENT = (
    "Mozilla/5.0 (compatible; SonicallyUndergroundFetch/1.0; "
    "+https://github.com/tre-mac/Sonically)"
)


def _get(url, accept):
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": accept,
            "Accept-Language": "en-US,en;q=0.9",
        },
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        body = response.read().decode("utf-8", "replace")
        status = response.status
    if status != 200:
        raise RuntimeError(f"HTTP {status} for {url}")
    return body


def _playlist_tracks():
    html = _get(EMBED_URL, "text/html")
    match = re.search(r'<script id="__NEXT_DATA__" type="application/json">(.*?)</script>', html)
    if not match:
        raise RuntimeError("playlist embed had no track data")
    payload = json.loads(match.group(1))
    entity = payload["props"]["pageProps"]["state"]["data"]["entity"]
    name = entity.get("name") or ""
    if "fresh finds" not in name.lower() or "hip" not in name.lower():
        raise RuntimeError(f"unexpected playlist {name!r}")
    songs = []
    for track in entity.get("trackList") or []:
        uri = track.get("uri") or ""
        track_match = re.fullmatch(r"spotify:track:([A-Za-z0-9]+)", uri)
        title = re.sub(r"\s+", " ", (track.get("title") or "").replace("\xa0", " ")).strip()
        artist = re.sub(r"\s+", " ", (track.get("subtitle") or "").replace("\xa0", " ")).strip()
        if not track_match or not title or not artist:
            continue
        songs.append({
            "rank": len(songs) + 1,
            "title": title,
            "artist": artist,
            "spotifyUrl": f"https://open.spotify.com/track/{track_match.group(1)}",
            "image": None,
        })
        if len(songs) == TOP_COUNT:
            break
    if len(songs) < TOP_COUNT:
        raise RuntimeError(f"only found {len(songs)} tracks")
    return songs


def _cover(track_url):
    endpoint = "https://open.spotify.com/oembed?url=" + urllib.parse.quote(track_url, safe="")
    last_error = None
    for attempt in range(3):
        try:
            payload = json.loads(_get(endpoint, "application/json"))
            image = payload.get("thumbnail_url") or ""
            if image.startswith("https://"):
                return image
            return None
        except (urllib.error.URLError, TimeoutError, OSError, ValueError, RuntimeError, json.JSONDecodeError) as error:
            last_error = error
            if attempt < 2:
                time.sleep(0.8 * (attempt + 1))
    print(f"cover art unavailable for {track_url}: {last_error}")
    return None


def build_payload():
    last_error = None
    songs = None
    for attempt in range(3):
        try:
            songs = _playlist_tracks()
            break
        except (urllib.error.URLError, TimeoutError, OSError, ValueError, RuntimeError, KeyError, json.JSONDecodeError) as error:
            last_error = error
            if attempt < 2:
                time.sleep(1.5 * (attempt + 1))
    if songs is None:
        raise RuntimeError(f"Fresh Finds Hip-Hop: {last_error}")
    for song in songs:
        song["image"] = _cover(song["spotifyUrl"])
        print(f"{song['rank']}. {song['title']} — {song['artist']}")
    covers = sum(1 for song in songs if song["image"])
    if covers < 4:
        raise RuntimeError(f"only {covers} cover images; oEmbed may have changed")
    return {
        "fetchedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": "Spotify Fresh Finds Hip-Hop",
        "sourceUrl": PLAYLIST_URL,
        "note": "Top 5 on Spotify's editorial Fresh Finds Hip-Hop playlist: new hip-hop from independent artists.",
        "songs": songs,
    }


def main():
    destination = Path(sys.argv[1] if len(sys.argv) > 1 else "data/underground-top5.json")
    payload = build_payload()
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(temporary, destination)
    print(f"Wrote {destination}")


if __name__ == "__main__":
    main()
