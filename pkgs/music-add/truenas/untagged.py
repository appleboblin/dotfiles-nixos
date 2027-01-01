"""Print the audio files that lack a title, artist or (for albums) album tag."""
import os, sys
from mediafile import MediaFile, UnreadableFileError
path, single = sys.argv[1], len(sys.argv) > 2
files = [path] if os.path.isfile(path) else [os.path.join(d, f) for d, _, fs in os.walk(path) for f in fs]
for f in sorted(files):
    if not f.lower().endswith((".m4a", ".flac", ".mp3", ".ogg", ".opus", ".wav", ".aif", ".aiff")): continue
    try: m = MediaFile(f)
    except UnreadableFileError: print("unreadable:", os.path.basename(f)); continue
    lacks = [t for t in ("title", "artist") + (() if single else ("album",)) if not getattr(m, t)]
    if lacks: print(os.path.basename(f), "has no", ", ".join(lacks))
