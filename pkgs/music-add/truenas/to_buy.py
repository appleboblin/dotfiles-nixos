#!/usr/bin/env python3
"""List incomplete albums, best first, from beets' database and MusicBrainz.
Changes nothing in the library. Lookups are cached, so it can stop and resume."""
import json, os, re, sqlite3, sys, time, unicodedata, urllib.error, urllib.parse, urllib.request
from collections import defaultdict

DB, CACHE, OUT = (os.environ.get(k, d) for k, d in (
    ("DB", "/config/library.db"), ("CACHE", "/config/to_buy_cache.json"), ("OUT", "/inbox/albums-to-buy.md")))
API = "https://musicbrainz.org/ws/2/"
cache = json.load(open(CACHE)) if os.path.exists(CACHE) else {}
last = 0.0

def get(path, **params):
    global last
    url = API + path + "?" + urllib.parse.urlencode({**params, "fmt": "json"})
    if url in cache: return cache[url]
    for attempt in range(40):
        time.sleep(max(0, last + 1.1 - time.time())); last = time.time()   # their limit: 1 per second
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "albums-to-buy/1.0"})
            data = json.load(urllib.request.urlopen(req, timeout=20)); break
        except (urllib.error.URLError, TimeoutError, ConnectionError, json.JSONDecodeError):
            time.sleep(1)
    else:
        return None   # not cached, so the next run tries again
    cache[url] = data
    if len(cache) % 20 == 0: save()
    return data

def save():
    json.dump(cache, open(CACHE + ".tmp", "w")); os.replace(CACHE + ".tmp", CACHE)

def norm(s):
    s = unicodedata.normalize("NFKD", s or "").lower()
    s = re.sub(r"\s*[\(\[](feat|with|deluxe|expanded|remaster|explicit|\d{4} remaster|bonus)[^\)\]]*[\)\]]", "", s)
    s = re.sub(r"\s+-\s+(\d{4} )?(remaster|single|ep|live|radio edit).*$", "", s)
    return "".join(c for c in s if c.isalnum())

def q(s): return '"' + re.sub(r'(["\\])', r"\\\1", s) + '"'
def main_artist(a): return re.split(r"\s*(?:;|, | feat\.? | ft\.? )", a)[0]
def group(r): return r.get("release-group", {})
def by(r, artist): return any(norm(artist) in (norm(c.get("name")), norm(c.get("artist", {}).get("name"))) for c in r.get("artist-credit", []) if isinstance(c, dict))

def named_album(artist, album):
    d = get("release", query=f"release:{q(album)} AND artist:{q(artist)} AND status:official", limit=50)
    if d is None: return "retry"
    hits = [r for r in d["releases"] if norm(r["title"]) == norm(album) and by(r, artist)
            and group(r).get("primary-type") in ("Album", "EP")]
    if not hits: return None
    # The most common track count is the standard edition
    counts = [r["track-count"] for r in hits]
    n = max(sorted(set(counts)), key=counts.count)
    return hits[0]["title"], n, group(hits[0])["id"]

def album_of_song(artist, title):
    d = get("recording", query=f"recording:{q(title)} AND artist:{q(artist)} AND primarytype:album AND status:official", limit=50)
    if d is None: return "retry"
    found = []
    for rec in d["recordings"]:
        if norm(rec["title"]) != norm(title) or not by(rec, artist): continue
        for r in rec.get("releases", []):
            g = group(r)
            if g.get("primary-type") == "Album" and not g.get("secondary-types") and by({"artist-credit": r.get("artist-credit") or rec["artist-credit"]}, artist):
                found.append((r.get("date") or "9999", r["title"], r["track-count"], g["id"]))
    if not found: return None
    _, title_, _, gid = min(found)
    counts = [f[2] for f in found if f[3] == gid]
    return title_, max(sorted(set(counts)), key=counts.count), gid

albums, totals = defaultdict(set), {}
for artist, album, title, total, discs in sqlite3.connect(f"file:{DB}?mode=ro", uri=True).execute(
        "select coalesce(nullif(albumartist,''),artist), album, title, tracktotal, disctotal from items"):
    albums[(artist, album)].add(title)
    if total and (discs or 1) <= 1: totals[(artist, album)] = max(total, totals.get((artist, album), 0))

want, unknown, singles, retry = {}, [], [], []
for i, ((artist, album), titles) in enumerate(sorted(albums.items()), 1):
    if i % 50 == 0: print(f"{i}/{len(albums)}", file=sys.stderr, flush=True)
    a = main_artist(artist)
    # The song's own tags usually say how many tracks the album has; 3 or fewer is a single
    total = totals.get((artist, album), 0)
    if album and total > 3: found = album, total, None
    elif 0 < total <= 3: found = None
    else: found = named_album(a, album) if album else None
    jobs = [(found, titles)] if found else [(album_of_song(a, t), {t}) for t in titles]
    for res, ts in jobs:
        if res == "retry": retry.append((artist, album))
        elif res is None: (singles if norm(album) in {norm(t) for t in ts} else unknown).append((artist, album or "?", sorted(ts)))
        else:
            name, total, gid = res
            w = want.setdefault((norm(a), norm(name)), [artist, name, total, set(), gid])
            w[3].update(ts); w[4] = w[4] or gid
save()

rows = sorted(want.values(), key=lambda w: (-len({norm(t) for t in w[3]}), w[0].lower(), w[1].lower()))
have = lambda w: len({norm(t) for t in w[3]})
missing = [w for w in rows if have(w) < w[2]]
esc = lambda s: s.replace("|", "\\|")
with open(OUT + ".tmp", "w") as f:
    f.write(f"# Albums to buy\n\n{len(missing)} incomplete, {len(rows) - len(missing)} complete. Albums with the most songs I already have come first.\n\n")
    f.write("| Artist | Album | Have | Songs I have |\n| --- | --- | --- | --- |\n")
    for w in missing: f.write(f"| {esc(w[0])} | {f'[{esc(w[1])}](https://musicbrainz.org/release-group/{w[4]})' if w[4] else esc(w[1])} | {have(w)} of {w[2]} | {esc(', '.join(sorted(w[3])))} |\n")
    for head, items in (("Singles with no album found", singles), ("Not found on MusicBrainz", unknown)):
        if items: f.write(f"\n## {head}\n\n" + "".join(f"- {a}: {t if t == ', '.join(s) else t + ' (' + ', '.join(s) + ')'}\n" for a, t, s in items))
    if retry: f.write(f"\n{len(retry)} not checked because MusicBrainz was busy. Run it again to fill them in.\n")
os.replace(OUT + ".tmp", OUT)
print(f"{len(missing)} albums to buy, {len(retry)} to retry -> {OUT}")
