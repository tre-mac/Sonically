#!/usr/bin/env python3
"""Fetch the current Billboard top 10 for the charts Sonically shows.

Billboard has no public API, and billboard.com does not allow cross-origin
browser fetches. This script reads the public chart pages (server-side) and
writes data/billboard-top10.json. A weekly GitHub Action runs it and publishes
the file on the unprotected `billboard-data` branch, which the page loads.
No API key is used.

Charts:
  hot-100        Billboard Hot 100
  rap-song       Hot Rap Songs          (Hip-Hop/Rap tab; not the year-end list)
  pop-songs      Pop Airplay
  country-songs  Hot Country Songs
"""

import html
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from html.parser import HTMLParser
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from spotify_links import attach_spotify_urls  # noqa: E402

CHARTS = [
    {
        "key": "hot-100",
        "slug": "hot-100",
        "label": "Hot 100",
        "name": "Billboard Hot 100",
        "title_must_contain": "Hot 100",
    },
    {
        "key": "rap",
        "slug": "rap-song",
        "label": "Hip-Hop/Rap",
        "name": "Hot Rap Songs",
        "title_must_contain": "Hot Rap Songs",
    },
    {
        "key": "pop",
        "slug": "pop-songs",
        "label": "Pop",
        "name": "Pop Airplay",
        "title_must_contain": "Pop Airplay",
    },
    {
        "key": "country",
        "slug": "country-songs",
        "label": "Country",
        "name": "Hot Country Songs",
        "title_must_contain": "Country",
    },
]

# Stat labels that sit in the same row as the artist name.
STAT_LABEL = re.compile(
    r"^(LW|PEAK|WEEKS ON CHART|WEEKS AT NO\. 1|NEW|RE-?\s?ENTRY)$",
    re.IGNORECASE,
)
USER_AGENT = (
    "Mozilla/5.0 (compatible; SonicallyBillboardFetch/1.0; "
    "+https://github.com/tre-mac/Sonically)"
)
IMAGE_HOST = "https://charts-static.billboard.com/"


class _RowParser(HTMLParser):
    """Pull rank, title, artist, and cover from each chart row."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.rows = []
        self._row_depth = 0
        self._row = None
        self._capture = None  # "title" or "label"
        self._capture_tag = None
        self._capture_depth = 0
        self._buf = []

    def handle_starttag(self, tag, attrs):
        attr = {key: value or "" for key, value in attrs}
        classes = attr.get("class", "").split()

        if tag == "ul" and "o-chart-results-list-row" in classes and self._row_depth == 0:
            self._row_depth = 1
            self._row = {"labels": [], "title": None, "image": None}
            return

        if self._row_depth:
            if tag == "ul":
                self._row_depth += 1
            if tag == "img" and self._row and not self._row["image"]:
                self._row["image"] = _cover_url(attr.get("data-lazy-src", ""), attr.get("src", ""))

        if self._capture:
            if tag == self._capture_tag:
                self._capture_depth += 1
            return

        if not self._row_depth:
            return
        if tag == "h3" and "c-title" in classes:
            self._begin_capture("title", tag)
        elif tag == "span" and "c-label" in classes:
            self._begin_capture("label", tag)

    def handle_endtag(self, tag):
        if self._capture and tag == self._capture_tag:
            self._capture_depth -= 1
            if self._capture_depth == 0:
                self._finish_capture()
        if self._row_depth and tag == "ul":
            self._row_depth -= 1
            if self._row_depth == 0 and self._row is not None:
                self.rows.append(self._row)
                self._row = None
                self._capture = None

    def handle_data(self, data):
        if self._capture is not None:
            self._buf.append(data)

    def _begin_capture(self, kind, tag):
        self._capture = kind
        self._capture_tag = tag
        self._capture_depth = 1
        self._buf = []

    def _finish_capture(self):
        text = re.sub(r"\s+", " ", html.unescape("".join(self._buf))).strip()
        if self._capture == "title" and text and self._row and not self._row["title"]:
            self._row["title"] = text
        elif self._capture == "label" and text and self._row:
            self._row["labels"].append(text)
        self._capture = None
        self._capture_tag = None
        self._buf = []


def _cover_url(lazy, src):
    for candidate in (lazy, src):
        if candidate.startswith(IMAGE_HOST):
            return candidate
    return None


def _fetch_html(url):
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "text/html",
            "Accept-Language": "en-US,en;q=0.9",
        },
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        final_url = response.geturl()
        body = response.read().decode("utf-8", "replace")
        status = response.status
    return status, final_url, body


def _songs_from_rows(rows):
    by_rank = {}
    for row in rows:
        rank = next((int(label) for label in row["labels"] if re.fullmatch(r"\d+", label)), None)
        if rank is None or not 1 <= rank <= 10 or rank in by_rank:
            continue
        artist = next(
            (
                label
                for label in row["labels"]
                if not re.fullmatch(r"\d+", label) and not STAT_LABEL.match(label)
            ),
            None,
        )
        if not row["title"] or not artist:
            continue
        by_rank[rank] = {
            "rank": rank,
            "title": row["title"],
            "artist": artist,
            "image": row["image"],
        }
    missing = [rank for rank in range(1, 11) if rank not in by_rank]
    if missing:
        raise RuntimeError(f"missing ranks {missing}")
    songs = [by_rank[rank] for rank in range(1, 11)]
    covers = sum(1 for song in songs if song["image"])
    if covers < 8:
        raise RuntimeError(f"only {covers} cover images; chart markup may have changed")
    return songs


def _fetch_chart(spec):
    url = f"https://www.billboard.com/charts/{spec['slug']}/"
    last_error = None
    for attempt in range(3):
        try:
            status, final_url, body = _fetch_html(url)
            if status != 200:
                raise RuntimeError(f"HTTP {status}")
            if "/year-end/" in final_url:
                raise RuntimeError(f"redirected to a year-end chart: {final_url}")
            title_match = re.search(r"<title>([^<]+)</title>", body)
            page_title = html.unescape(title_match.group(1)) if title_match else ""
            if spec["title_must_contain"].lower() not in page_title.lower():
                raise RuntimeError(f"unexpected page title {page_title!r}")
            date_match = re.search(r'id="chart-date-picker"[^>]*data-date="(\d{4}-\d{2}-\d{2})"', body)
            if not date_match:
                raise RuntimeError("chart date not found")
            parser = _RowParser()
            parser.feed(body)
            songs = _songs_from_rows(parser.rows)
            return {
                "key": spec["key"],
                "label": spec["label"],
                "name": spec["name"],
                "slug": spec["slug"],
                "url": f"https://www.billboard.com/charts/{spec['slug']}/",
                "date": date_match.group(1),
                "songs": songs,
            }
        except (RuntimeError, urllib.error.URLError, TimeoutError, OSError) as error:
            last_error = error
            if attempt < 2:
                time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"{spec['slug']}: {last_error}")


def build_payload():
    charts = {}
    for spec in CHARTS:
        chart = _fetch_chart(spec)
        charts[spec["key"]] = chart
        attach_spotify_urls(chart["songs"])
        exact = sum(1 for song in chart["songs"] if "/track/" in song["spotifyUrl"])
        print(
            f"{chart['name']}: week of {chart['date']} "
            f"({chart['songs'][0]['title']} — {chart['songs'][0]['artist']}); "
            f"{exact} exact Spotify links"
        )
    return {
        "fetchedAt": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "source": "https://www.billboard.com/charts/",
        "note": (
            "Parsed from Billboard's public chart pages. Spotify links are exact "
            "track URLs when SPOTIFY_CLIENT_ID and SPOTIFY_CLIENT_SECRET are set, "
            "otherwise a Spotify search for the title and artist."
        ),
        "charts": charts,
    }


def main():
    destination = Path(sys.argv[1] if len(sys.argv) > 1 else "data/billboard-top10.json")
    payload = build_payload()
    destination.parent.mkdir(parents=True, exist_ok=True)
    temporary = destination.with_suffix(".json.tmp")
    temporary.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    os.replace(temporary, destination)
    print(f"Wrote {destination}")


if __name__ == "__main__":
    main()
