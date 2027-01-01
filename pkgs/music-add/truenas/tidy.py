"""File the old library by the tags the songs already have: Artist/Album/NN Title.
  tidy.py preview   only write the report
  tidy.py full      fix the few tags below, then move the files. All other songs keep their contents.
Tags change only where an album would fall apart (logged with the old value in tidy-tags.tsv):
  - one album whose songs each name other album artists gets one album artist
  - a value that is there twice ("Choose;Choose") is kept once
  - Games: every game is one album, in Games/<album>
  - Top 40: every song becomes a single of its artist
Songs that lack a tag stay where they are and are listed. Where two copies of a song would get
the same place, the best quality gets it and the other goes to /inbox/replaced.
Stops when /inbox/.tidy is removed; run it again to carry on."""
import os, re, shutil, sqlite3, sys
from collections import Counter, defaultdict
from beets import config, plugins
from beets.library import Library
from mediafile import MediaFile
FULL = sys.argv[1] == "full"; FLAG = "/inbox/.tidy"; MUSIC = b"/music"; ASIDE = b"/inbox/replaced"; LOG = "/config/tidy-moves.tsv"
AUDIO = (b".flac", b".mp3", b".m4a", b".ogg", b".opus", b".wav", b".aif", b".aiff", b".wma")
config.read(); plugins.load_plugins()
DB = "/config/library.db"
if not FULL:
    # The preview does everything to a copy of the database
    real, DB = sqlite3.connect(f"file:{DB}?mode=ro", uri=True), "/tmp/tidy-preview.db"
    if os.path.exists(DB): os.remove(DB)
    copy = sqlite3.connect(DB); real.backup(copy); copy.close(); real.close()
lib = Library(DB, "/music")

def rel(p): return os.fsdecode(os.path.relpath(p, MUSIC))
def quality(i):
    if i.format in ("FLAC", "ALAC", "WAV", "AIFF", "Windows Media Lossless"): return (1, i.bitdepth or 16, i.samplerate or 0)
    return (0, i.bitrate * (1.3 if i.format in ("AAC", "OGG", "Opus") else 1), 0)
def label(i): return f"{i.format} {i.bitrate // 1000} kbps"
def free(p):
    base, ext = os.path.splitext(p); n = 1
    while os.path.exists(p): p = base + b"." + str(n).encode() + ext; n += 1
    return p
def move(a, b):
    b = free(b); os.makedirs(os.path.dirname(b), exist_ok=True); shutil.move(os.fsdecode(a), os.fsdecode(b))
    with open(LOG, "a") as f: f.write(f"{os.fsdecode(a)}\t{os.fsdecode(b)}\n")
    return b

# --- Tags that would make a mess
# Folders whose tags don't name the game: album name to use. Their track numbers come from the file names.
GAMES = {"Games/Burnout/Burnout Revenge": "Burnout Revenge", "Games/Castle Crashers": "Castle Crashers",
         "Games/The Witcher/The Witcher 3": "The Witcher 3: Wild Hunt", "Games/The Legend of Zelda/Wind Waker": "The Legend of Zelda: The Wind Waker"}
VA = "Various Artists"
def is_game(p): return p.startswith(("Games/", "Borderlands/"))
def plain(s): return "".join(c for c in s.lower() if c.isalnum())
def once(s, loose):
    """'A;A' -> 'A'. loose also takes 'X - A;A' -> 'A'. Any other text with a ; stays."""
    a, sep, b = s.partition(";")
    x, y = plain(a), plain(b)
    return b.strip() if sep and y and (x == y or loose and len(y) >= 4 and y in x) else s
def no_guests(a): return re.split(r"\s+[(\[]?(?:feat|ft|featuring)\b\.?\s|\s+in collaboration with\s|\s*\{|;", a, flags=re.I)[0].strip()
SPLIT = re.compile(r"\s*,\s*|\s+(?:&|\+|[xX](?!\s+(?:&|\+|[xX]|vs|[aA]nd)\s)|vs\.?|[aA]nd)\s+")   # not the X of "Lil Nas X & ..."

items = [i for i in lib.items() if os.path.exists(i.path)]
new, groups = defaultdict(dict), []   # item id -> changed fields; songs that form one album
def val(i, k): return new[i.id].get(k, i[k])
def put(i, k, v):
    if i[k] != v: new[i.id][k] = v
    else: new[i.id].pop(k, None)
byalbum = defaultdict(list)
for i in items:
    p = rel(i.path)
    if p.startswith("Top 40/"): continue
    for k in ("title", "album"): put(i, k, once(i[k], True))
    for k in ("artist", "albumartist"): put(i, k, once(i[k], False))
    for folder, game in GAMES.items():
        if p.startswith(folder):
            put(i, "album", game)
            n = re.match(r"(\d{1,3})\b", os.path.basename(p))
            if n: put(i, "track", int(n[1]))
            if not i.albumartist: put(i, "albumartist", VA)
    if is_game(p) and i.albumartist == "Various Artist": put(i, "albumartist", VA)
    if val(i, "album"): byalbum[(os.path.dirname(i.path), val(i, "album").lower())].append(i)
for (folder, _), songs in byalbum.items():
    names = Counter(val(i, "albumartist") for i in songs)
    if len({n.lower() for n in names}) > 1 and (len(songs) >= 4 or is_game(rel(folder) + "/")):
        first, n = Counter(SPLIT.split(no_guests(a))[0] for a in names.elements()).most_common(1)[0]
        owner = first if n * 3 >= len(songs) * 2 and any(i.albumartist == first for i in items) else VA
        for i in songs: put(i, "albumartist", owner)
    if any(k in new[i.id] for i in songs for k in ("album", "albumartist")): groups.append(songs)
# CD folders that now share one album name: say which CD, or their songs would be mixed
cds = defaultdict(dict)
for songs in groups:
    n = re.search(r"(?:cd|disc)\s*(\d+)$", rel(os.path.dirname(songs[0].path)), re.I)
    if n: cds[(val(songs[0], "albumartist"), val(songs[0], "album").lower())][int(n[1])] = songs
for discs in cds.values():
    if len(discs) < 2: continue
    spelling = Counter(val(i, "album") for songs in discs.values() for i in songs).most_common(1)[0][0]
    for n, songs in discs.items():
        for i in songs: put(i, "disc", n); put(i, "disctotal", max(discs)); put(i, "album", spelling)
    groups = [g for g in groups if not any(g is songs for songs in discs.values())] + [[i for songs in discs.values() for i in songs]]
# Top 40
chart = [i for i in items if rel(i.path).startswith("Top 40/") and i.title and i.artist]
charted = {i.id for i in chart}; spell = defaultdict(Counter)
for i in items:
    if i.id not in charted and val(i, "albumartist"): spell[val(i, "albumartist").lower()][val(i, "albumartist")] += 1
mine = {k: c.most_common(1)[0][0] for k, c in spell.items()}
charts = defaultdict(Counter)
for i in chart: charts[no_guests(i.artist).lower()][no_guests(i.artist)] += 1
DUOS = ("suzan & freek", "lucas & steve", "nick & simon", "tones and i")   # one act, not two artists
def owner_of(artist):
    """The artist a chart song goes to: the first one named."""
    a = no_guests(artist); first = SPLIT.split(a)[0]
    for d in DUOS:
        if a.lower() == d or a.lower().startswith(d + " "): first = a[:len(d)]; break
    else:
        if first.lower() not in mine and a.lower() in mine: first = a   # Simon & Garfunkel
    if first.lower() in mine: return mine[first.lower()]
    return charts[first.lower()].most_common(1)[0][0] if first.lower() in charts else first
for i in chart:
    for k, v in (("albumartist", owner_of(i.artist)), ("album", i.title), ("track", 1), ("tracktotal", 1), ("disc", 1), ("disctotal", 1), ("comp", False)): put(i, k, v)
    groups.append([i])

grouped = {i.id for g in groups for i in g}
groups += [[i] for i in items if new[i.id] and i.id not in grouped]   # only a title or artist
tags, unwritable, unchanged_tags = [], [], []
def write(i, fields):
    mf = MediaFile(os.fsdecode(i.path))
    if getattr(getattr(mf.mgfile, "tags", None), "version", None) == (2, 3, 0): mf.id3v23 = True   # keep the tag version
    for k, v in fields.items(): setattr(mf, k, v)
    if "albumartist" in fields:
        if mf.albumartists: mf.albumartists = [fields["albumartist"]]
        for k in ("albumartist_sort", "albumartists_sort", "albumartist_credit", "albumartists_credit", "mb_albumartistid", "mb_albumartistids"):
            if getattr(mf, k): setattr(mf, k, None)
    if i.id in charted and mf.mb_albumid: mf.mb_albumid = None
    mf.save()
stopped = 0
for g in groups:
    if FULL and not os.path.exists(FLAG): stopped = 1; break
    for i in g:
        ch = new[i.id]
        if not ch: continue
        if not os.access(i.path, os.W_OK): unwritable.append(rel(i.path))
        if FULL:
            try: write(i, ch)
            except Exception as e: unchanged_tags.append(f"{rel(i.path)}: {e}"); continue
            with open("/config/tidy-tags.tsv", "a") as f: f.writelines(f"{rel(i.path)}\t{k}\t{i[k]}\t{v}\n" for k, v in ch.items())
            i.mtime = int(os.path.getmtime(i.path))
        tags.append((rel(i.path), ", ".join(f"{k} {i[k] or '(none)'} → {v}" for k, v in ch.items() if k in ("title", "artist", "album", "albumartist") or k in ("track", "disc") and i.id not in charted)))
        i.update(ch)
        if i.id in charted or "albumartist" in ch: i.update({"mb_albumartistid": "", "albumartist_sort": "", "albumartist_credit": ""})
    if any(i.id in grouped for i in g):
        together = defaultdict(list)
        for i in g: together[(i.albumartist, i.album.lower())].append(i)
        for part in together.values():
            old = {i.album_id for i in part if i.album_id}; lib.add_album(part)
            for a in map(lib.get_album, old):
                if a and not list(a.items()): a.remove(with_items=False)
    else:
        for i in g: i.store()

# --- Where every song goes
lacking, places, right, found = [], defaultdict(list), 0, []
for i in lib.items():
    if not os.path.exists(i.path): continue
    miss = [n for n, v in (("title", i.title), ("artist", i.artist), ("album", i.album), ("album artist", i.albumartist), ("track number", i.track)) if not v]
    if miss: lacking.append((rel(i.path), ", ".join(miss))); continue
    dest = i.destination()
    if is_game(rel(i.path)): dest = os.path.join(MUSIC, b"Games", *os.path.relpath(dest, MUSIC).split(b"/")[1:])
    found.append((i, dest))
for i, d in found: places[os.path.splitext(d)[0].lower()].append((i, d))

winners, aside, clash = [], [], []
for group in places.values():
    group.sort(key=lambda x: (quality(x[0]), x[0].path == x[1]), reverse=True)
    best, dest = group[0]; winners.append((best, dest))
    for i, d in group[1:]:
        if abs(i.length - best.length) <= 5: aside.append((i, best))
        else: clash.append((rel(i.path), rel(best.path)))
# Folders that differ only in capitals become one: the most common spelling
spellings, moves = defaultdict(Counter), []
def parts(d): return os.path.relpath(d, MUSIC).split(b"/")
for _, d in winners:
    ps = parts(d)
    for n in range(1, len(ps)): spellings[b"/".join(ps[:n]).lower()][ps[n - 1]] += 1
spelled = {k: max(c, key=lambda s: (c[s], s)) for k, c in spellings.items()}
for i, d in winners:
    ps = parts(d); d = os.path.join(MUSIC, *(spelled[b"/".join(ps[:n + 1]).lower()] for n in range(len(ps) - 1)), ps[-1])
    if i.path != d: moves.append((i, d))
    else: right += 1

done = 0
def go(): return os.path.exists(FLAG)
if FULL:
    goes_to = defaultdict(set)
    for i, best in aside:
        if stopped or not go(): stopped = 1; break
        goes_to[os.path.dirname(i.path)].add(None); move(i.path, os.path.join(ASIDE, os.path.relpath(i.path, MUSIC))); i.remove()
    for i, dest in moves:
        if stopped or not go(): stopped = 1; break
        old = i.path; new = move(old, dest); i.path = new; i.store(); done += 1
        goes_to[os.path.dirname(old)].add(os.path.dirname(new))
        if done % 500 == 0: print(f"Tidying: {done} of {len(moves)}", flush=True)
    # Covers follow once all songs of a folder have left it; empty folders go
    for d in sorted(goes_to, key=len, reverse=True):
        if d in goes_to[d] or not os.path.isdir(d): continue
        left = os.listdir(d)
        if any(f.lower().endswith(AUDIO) or os.path.isdir(os.path.join(d, f)) for f in left): continue
        targets = goes_to[d] - {None}
        for f in left:
            if not f.lower().endswith((b".jpg", b".jpeg", b".png")): continue
            to = os.path.join(next(iter(targets)), f) if len(targets) == 1 else None
            if to is None or os.path.exists(to): to = os.path.join(ASIDE, os.path.relpath(os.path.join(d, f), MUSIC))
            move(os.path.join(d, f), to)
        while d != MUSIC and os.path.isdir(d) and not os.listdir(d): os.rmdir(d); d = os.path.dirname(d)

shut = sorted({rel(d) for d in {os.path.dirname(i.path) for i, _ in moves + aside} if os.path.isdir(d) and not os.access(d, os.W_OK)})
out = "/inbox/tidy-report.md"
with open(out + ".tmp", "w") as f:
    f.write(f"# {'Tidied' if FULL else 'Preview, nothing changed'}\n\n- Already in the right place: {right}\n- {'Moved' if FULL else 'To move'}: {done if FULL else len(moves)}\n"
            f"- Second copies {'moved' if FULL else 'to move'} to `replaced`: {len(aside)}\n- Missing a tag, left alone: {len(lacking)}\n- Same place but different length, left alone: {len(clash)}\n- Tags {'fixed' if FULL else 'to fix'}: {len(tags)} songs\n")
    for head, rows in (("No permission to change these songs", unwritable), ("No permission to move songs out of these folders", shut), ("Tags that could not be written", unchanged_tags)):
        if rows: f.write(f"\n## {head}\n\n{len(rows)}\n\n" + "".join(f"- {r}\n" for r in rows[:200]))
    if lacking:
        f.write("\n## Missing a tag\n\n" + "".join(f"- {n} without {k}\n" for k, n in Counter(m for _, m in lacking).most_common()) + "\n")
        f.writelines(f"- {p}: no {m}\n" for p, m in sorted(lacking))
    if clash: f.write("\n## Same place, different length\n\n" + "".join(f"- {a} (other: {b})\n" for a, b in sorted(clash)))
    if aside: f.write("\n## Second copies\n\n" + "".join(f"- {rel(i.path)} ({label(i)}), better: {rel(b.path)} ({label(b)})\n" for i, b in aside))
    if tags: f.write("\n## Tags\n\n" + "".join(f"- {p}: {c}\n" for p, c in sorted(tags)))
    if not FULL: f.write("\n## Moves\n\n" + "".join(f"- {rel(i.path)} → {rel(d)}\n" for i, d in sorted(moves, key=lambda m: m[0].path)))
os.replace(out + ".tmp", out)
print("Tidying stopped" if stopped else f"Tidy {sys.argv[1]} finished: {len(moves)} moves", flush=True); sys.exit(3 if stopped else 0)
