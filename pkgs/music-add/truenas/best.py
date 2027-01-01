"""After an import: where a song is now in the library twice, keep the best quality.
Usage: best.py <highest item id before the import> [-s for loose songs]
The other copy is moved to /inbox/replaced, never deleted. Two files count as the same song
when artist and title match and their lengths differ by at most 5 seconds."""
import os, re, shutil, sys, unicodedata
from beets.library import Library

before, songs = int(sys.argv[1]), len(sys.argv) > 2
MUSIC, ASIDE = b"/music", b"/inbox/replaced"
lib = Library("/config/library.db", "/music")

def norm(s):
    s = unicodedata.normalize("NFKD", s or "").lower()
    s = re.sub(r"\s*[\(\[](feat|with|explicit|\d{4} remaster|remaster)[^\)\]]*[\)\]]", "", s)
    s = re.sub(r"\s+-\s+(\d{4} )?remaster(ed)?.*$", "", s)
    return "".join(c for c in s if c.isalnum())
def main(a): return norm(re.split(r"\s*(?:;|,|&| feat\.? | ft\.? )\s*", a or "")[0])
def quality(i):
    if i.format in ("FLAC", "ALAC", "WAV", "AIFF", "Windows Media Lossless"):
        return (1, i.bitdepth or 16, i.samplerate or 0)
    return (0, i.bitrate * (1.3 if i.format in ("AAC", "OGG", "Opus") else 1), 0)   # these sound better per bit than MP3
def better(a, b):
    a, b = quality(a), quality(b)
    return a[1] > b[1] * 1.05 if a[0] == b[0] == 0 else a > b
def free(p):
    base, ext = os.path.splitext(p); n = 1
    while os.path.exists(p): p = base + b"." + str(n).encode() + ext; n += 1
    return p
def label(i): return f"{i.format} {i.bitrate // 1000} kbps"

def set_aside(i):
    dest = free(os.path.join(ASIDE, os.path.relpath(i.path, MUSIC)))
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.move(os.fsdecode(i.path), os.fsdecode(dest))
    old = os.path.dirname(i.path); i.remove()
    if set(os.listdir(old)) <= {b"cover.jpg", b"cover.png"} and old != MUSIC: shutil.rmtree(old)

PLACE = ("album albumartist albumartist_sort track tracktotal disc disctotal year month day comp "
         "mb_albumid mb_albumartistid mb_releasegroupid mb_trackid mb_releasetrackid albumtype album_id").split()
def take_place(keep, lose):
    """keep gets the album position, tags and file name of lose, which is set aside."""
    path = os.path.splitext(lose.path)[0] + os.path.splitext(keep.path)[1]
    fields = {k: lose[k] for k in PLACE if k in lose}
    was_album = keep.get_album(); olddir = os.path.dirname(keep.path)
    # First out of the way, so the folder still exists afterwards
    tmp = free(os.path.join(os.path.dirname(path), b".swap" + os.path.splitext(path)[1]))
    shutil.move(os.fsdecode(keep.path), os.fsdecode(tmp))
    set_aside(lose)
    path = free(path); os.replace(tmp, path)
    keep.path = path; keep.update(fields); keep.write(); keep.store()
    if was_album and was_album.id != keep.album_id and not list(was_album.items()): was_album.remove(with_items=False)
    if olddir != os.path.dirname(path) and os.path.isdir(olddir) and not os.listdir(olddir): os.rmdir(olddir)

items = list(lib.items()); old = [i for i in items if i.id <= before]
index = {}
for i in old: index.setdefault((main(i.albumartist or i.artist), norm(i.title)), []).append(i)
for n in [i for i in items if i.id > before]:
    for o in index.get((main(n.albumartist or n.artist), norm(n.title)), []):
        if abs(n.length - o.length) > 5: continue
        if not songs and norm(o.album) != norm(n.album): continue   # the same song on another album stays there
        if songs:
            if better(n, o): take_place(n, o); print(f"{n.title}: new {label(n)} replaces {label(o)}")
            else: set_aside(n); print(f"{n.title}: kept your {label(o)}, new {label(n)} set aside")
        elif better(n, o): set_aside(o); print(f"{n.title}: new {label(n)} replaces {label(o)}")
        else:
            # Already in its place in this album: only the new copy has to go
            if (o.disc, o.track) == (n.disc, n.track) and os.path.dirname(o.path) == os.path.dirname(n.path): set_aside(n)
            else: take_place(o, n)
            print(f"{n.title}: kept your {label(o)}, new {label(n)} set aside")
        break
