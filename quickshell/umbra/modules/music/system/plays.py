"""Orbit's own count of what you play, in one small database on this computer. Nothing is sent anywhere.

plays.py DB add JSON            songs Spotify says you played: [[seconds, uri, name, artist, album, ms], ...]
plays.py DB import FILE         the listening history Spotify sends you (the zip, or one of its .json files)
plays.py DB stats DAYS          numbers for the last DAYS days, 0 for all of it
Each prints one line of JSON.
"""
import collections
import datetime
import json
import os
import sqlite3
import sys
import zipfile

LISTENED = 30_000  # shorter than this was skipped, not played (the same line Spotify draws)


def connect(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    db = sqlite3.connect(path, timeout=10)
    db.execute("CREATE TABLE IF NOT EXISTS plays (at INTEGER, uri TEXT, name TEXT, artist TEXT, album TEXT, ms INTEGER, "
               "file INTEGER DEFAULT 0, UNIQUE (at, uri))")
    db.execute("CREATE INDEX IF NOT EXISTS plays_at ON plays (at)")
    return db


def file_span(db):
    return db.execute("SELECT MIN(at), MAX(at) FROM plays WHERE file = 1").fetchone()


def add(db, rows):
    low, high = file_span(db)
    new = [r for r in rows if not (high and low <= r[0] <= high)]  # the file already has that time
    before = db.total_changes
    db.executemany("INSERT OR IGNORE INTO plays (at, uri, name, artist, album, ms) VALUES (?, ?, ?, ?, ?, ?)", new)
    return {"added": db.total_changes - before}


def when(text):
    text = text.strip().rstrip("Z").replace("T", " ")
    kind = "%Y-%m-%d %H:%M:%S" if text.count(":") == 2 else "%Y-%m-%d %H:%M"
    return int(datetime.datetime.strptime(text[:19], kind).replace(tzinfo=datetime.timezone.utc).timestamp())


def entry(x):
    """One play from either of Spotify's two files, or None (podcasts, videos, broken lines)."""
    try:
        if "ts" in x:
            if not x.get("master_metadata_track_name"):
                return None
            return (when(x["ts"]), x.get("spotify_track_uri") or "", x["master_metadata_track_name"],
                    x.get("master_metadata_album_artist_name") or "", x.get("master_metadata_album_album_name") or "", int(x["ms_played"]))
        if "endTime" in x and x.get("trackName"):
            # this file has no links: the name stands in, so the same song at the same minute counts once
            return (when(x["endTime"]), "name:" + x["artistName"] + "|" + x["trackName"], x["trackName"], x["artistName"], "", int(x["msPlayed"]))
    except (KeyError, ValueError, TypeError, AttributeError):
        pass
    return None


def files_in(path):
    if not zipfile.is_zipfile(path):
        with open(path, encoding="utf-8") as f:
            yield json.load(f)
        return
    with zipfile.ZipFile(path) as z:
        for n in z.namelist():
            base = os.path.basename(n).lower()
            if base.startswith(("streaming_history_audio", "streaminghistory", "endsong")) and base.endswith(".json") and "podcast" not in base:
                yield json.loads(z.read(n).decode("utf-8"))


def take_file(db, path):
    rows = [e for part in files_in(path) if isinstance(part, list) for e in map(entry, part) if e]
    if not rows:
        return {"error": "There is no listening history in that file"}
    low, high = min(r[0] for r in rows), max(r[0] for r in rows)
    # what Orbit counted itself in that time is in the file too
    db.execute("DELETE FROM plays WHERE file = 0 AND at BETWEEN ? AND ?", (low, high))
    before = db.total_changes
    db.executemany("INSERT OR IGNORE INTO plays (at, uri, name, artist, album, ms, file) VALUES (?, ?, ?, ?, ?, ?, 1)", rows)
    return {"added": db.total_changes - before, "from": low}


def stats(db, days):
    now = datetime.datetime.now()
    first = db.execute("SELECT MIN(at) FROM plays").fetchone()[0]
    day0 = now.replace(hour=0, minute=0, second=0, microsecond=0)
    start = int((day0 - datetime.timedelta(days=days - 1)).timestamp()) if days else 0
    songs, by_name, artists = collections.Counter(), collections.Counter(), collections.Counter()
    hours, bars = [0] * 24, collections.Counter()
    ms = total = 0
    by_day = 0 < days <= 31
    unit = "day" if by_day else "week" if days else "month"

    def bucket(d):
        if unit == "day":
            return d.toordinal()
        return (d - datetime.timedelta(days=d.weekday())).toordinal() if unit == "week" else d.year * 12 + d.month - 1

    for at, uri, name, artist, length in db.execute("SELECT at, uri, name, artist, ms FROM plays WHERE at >= ?", (start,)):
        ms += length
        if length < LISTENED:
            continue
        d = datetime.datetime.fromtimestamp(at)
        total += 1
        songs[uri] += 1
        by_name[(name + "|" + artist).lower()] += 1
        artists[artist.lower()] += 1
        hours[d.hour] += 1
        bars[bucket(d.date())] += 1
    chart = []
    if total:
        last, step = bucket(now.date()), 7 if unit == "week" else 1
        begin = bucket(datetime.date.fromtimestamp(start)) if days else min(bars)
        for k in range(max(begin, last - 59 * step), last + 1, step):
            date = datetime.date(k // 12, k % 12 + 1, 1) if unit == "month" else datetime.date.fromordinal(k)
            chart.append([date.isoformat(), bars[k]])
    return {"plays": total, "ms": ms, "artists": len(artists), "songs": len(by_name), "since": first, "whole": bool(first and first <= start + 86400) or (not days and bool(file_span(db)[0])),
            "hour": hours.index(max(hours)) if total else -1, "unit": unit, "chart": chart,
            "byUri": dict(songs.most_common(3000)), "byName": dict(by_name.most_common(3000)), "byArtist": dict(artists.most_common(1000))}


def main():
    db = connect(sys.argv[1])
    what, arg = sys.argv[2], sys.argv[3]
    try:
        with db:
            out = add(db, json.loads(arg)) if what == "add" else take_file(db, arg) if what == "import" else stats(db, int(arg))
    except (OSError, ValueError, zipfile.BadZipFile, sqlite3.Error) as e:
        out = {"error": "That file could not be read" if what == "import" else str(e)}
    print(json.dumps(out))


if __name__ == "__main__":
    main()
