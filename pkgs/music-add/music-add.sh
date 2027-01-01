# music-add <album folder | song file>...   Upload music to TrueNAS, where beets files it.
host=${MUSIC_HOST:-truenas}; inbox=${MUSIC_INBOX:-/mnt/zimablade/share/music-inbox}
[ $# -gt 0 ] || { echo "Usage: music-add <album folder | song file>...   or: music-add --to-buy | --tidy-preview | --tidy | --tidy-stop | --tidy-report" >&2; exit 2; }
case $1 in
  --to-buy) exec ssh "$host" "cat $inbox/albums-to-buy.md" ;;
  # File the old library by its own tags: first look, then do it
  --tidy-preview) exec ssh "$host" "echo preview > $inbox/.tidy && echo 'Started. Look with: music-add --tidy-report'" ;;
  --tidy) exec ssh "$host" "echo full > $inbox/.tidy && echo 'Started. Look with: music-add --tidy-report'" ;;
  --tidy-stop) exec ssh "$host" "rm -f $inbox/.tidy && echo 'Stopping. Start again to carry on.'" ;;
  --tidy-report) exec ssh "$host" "cat $inbox/tidy-report.md" ;;
  -*) echo "Unknown option: $1" >&2; exit 2 ;;
esac
for p in "$@"; do [ -e "$p" ] || { echo "Not found: $p" >&2; exit 2; }; done

# One SSH connection for everything, so the YubiKey is touched once
sock=$(mktemp -u "${XDG_RUNTIME_DIR:-/tmp}/music-add.XXXXXX")
ssh -M -S "$sock" -o ControlPersist=yes -fN "$host"
trap 'ssh -S "$sock" -O exit "$host" 2>/dev/null || true' EXIT
r() { ssh -S "$sock" "$host" "$@"; }

for p in "$@"; do
  p=$(realpath -- "$p"); name=$(basename -- "$p")
  if [ -d "$p" ]; then kind=albums; else kind=songs; fi
  q=$(printf %q "$name"); up="$inbox/.uploading"
  if r "test -e $inbox/$kind/$q"; then
    echo "$name is already in the inbox, waiting for a decision. Skipped."; continue
  fi
  echo "Uploading $name"
  # Interrupted uploads stay in .uploading and resume; beets only sees finished ones
  rsync -rtp --partial --info=progress2 --chmod=D2770,F660 -e "ssh -S $sock" -- "$p" "$host:$up/"
  r "rm -f $inbox/results/$q.txt; mv -- $up/$q $inbox/$kind/$q"
  echo "Tagging..."
  for _ in $(seq 60); do
    r "test -e $inbox/results/$q.txt" && break; sleep 5
  done
  r "cat $inbox/results/$q.txt" 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g; /^$/d; /^ERROR/,$b; /^\/inbox/,$d' | grep . || echo "Still being tagged. Look later in $inbox/results/"
done
