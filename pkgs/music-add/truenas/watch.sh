#!/bin/sh
# Imports whatever music-add puts in /inbox/albums and /inbox/songs.
# The outcome goes to /inbox/results/<name>.txt. Delete that file to try again.
umask 0007
mkdir -p /inbox/albums /inbox/songs /inbox/results /inbox/replaced /inbox/.uploading
audio() { find "$1" -type f \( -iname '*.m4a' -o -iname '*.flac' -o -iname '*.mp3' -o -iname '*.ogg' -o -iname '*.opus' -o -iname '*.wav' -o -iname '*.aif*' \) 2>/dev/null | wc -l; }

# First start only: read the existing library, so songs already there are recognised
if [ -z "$ONCE" ] && [ ! -e /config/library-read ]; then
  echo "Reading the existing library. Uploads wait until this is done."
  sh /config/index.sh > /config/index.log 2>&1 && touch /config/library-read || { echo "Failed, see /config/index.log"; sleep 300; exit 1; }
  echo "Library read."
fi
rm -f /config/buy-list-started

while :; do
  # music-add --tidy-preview / --tidy: file the old library by its own tags. Uploads wait meanwhile.
  if [ -e /inbox/.tidy ]; then
    mode=$(cat /inbox/.tidy); [ "$mode" = full ] || mode=preview
    python3 /config/tidy.py "$mode"; code=$?
    [ "$code" -eq 3 ] || rm -f /inbox/.tidy
    [ "$code" -eq 0 ] && [ "$mode" = full ] && touch /config/tidy-done
  fi
  # Once a day after the tidying, in the background: the list of incomplete albums
  if [ -z "$ONCE" ] && [ -e /config/tidy-done ] && [ -z "$(find /config/buy-list-started -mmin -1440 2>/dev/null)" ]; then
    touch /config/buy-list-started; python3 /config/to_buy.py &
  fi
  for item in /inbox/albums/* /inbox/songs/*; do
    [ -e "$item" ] || continue
    name=${item##*/}; res="/inbox/results/$name.txt"
    [ -e "$res" ] && continue
    before=$(audio "$item"); flag=; how=; swaps=; case $item in /inbox/songs/*) flag=-s ;; esac
    bad=$(python3 /config/untagged.py "$item" $flag 2>&1)
    extra=; [ -n "$bad" ] && extra="-c /config/lookup.yaml"
    if [ "$before" -eq 0 ]; then out=; code=0
    else
      last=$(beet ls -f '$id' | sort -n | tail -1)
      out=$(beet $extra import -q $flag "$item" 2>&1); code=$?
      [ "$code" -eq 0 ] && { swaps=$(python3 /config/best.py "${last:-0}" $flag 2>&1); code=$?; }
      [ -n "$swaps" ] && out="Songs you already had:
$swaps
$out"
    fi
    left=$(audio "$item")
    if [ "$before" -eq 0 ]; then status="NO MUSIC FOUND"
    elif [ "$code" -ne 0 ]; then status="ERROR"
    elif [ "$left" -eq 0 ]; then status=ADDED; [ -n "$bad" ] && how=", with tags looked up"
    else status="NEEDS YOU"; [ -n "$bad" ] && out="Missing tags, and no sure match: $bad
$out"; fi
    printf '%s: %s of %s files moved to the library%s\n%s\n' "$status" "$((before - left))" "$before" "$how" "$out" > "$res.tmp"
    mv "$res.tmp" "$res"
    # Only the leftovers of a finished import (covers, .m3u) are thrown away
    [ "$status" = ADDED ] && rm -rf "$item"
  done
  [ -n "$ONCE" ] && exit 0
  sleep 10
done
