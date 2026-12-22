# Body of the disk-alerts command. disk-alerts.nix sets $user and $threshold.

# Fails when the user isn't logged in, so the next check tries again
notify() { # title, message
  local uid
  uid=$(id -u "$user")
  [[ -S /run/user/$uid/bus ]] || return 1
  setpriv --reuid="$user" --regid="$(id -g "$user")" --init-groups \
    env DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
    timeout 10 notify-send --urgency=critical --app-name="Disk alerts" \
    --icon=drive-harddisk "$1" "$2"
}

active=()

# Notifies about a new problem once, then once a day for as long as it lasts
problem() { # id, title, message
  local id=${1//\//_}
  active+=("$id")
  echo "$2: $3"
  [[ -z $(find "$STATE_DIRECTORY" -name "$id" -mmin -1430) ]] || return 0
  if notify "$2" "$3"; then
    touch "$STATE_DIRECTORY/$id"
  else
    echo "Couldn't show the notification, will try again at the next check"
  fi
}

check_space() { # name, percent used, free
  if (( $2 >= 95 )); then
    problem "space-critical-$1" "$1 is almost full" "$2% used, $3 free. Free up space now."
  elif (( $2 >= threshold )); then
    problem "space-low-$1" "$1 is running low on space" "$2% used, $3 free."
  fi
}

check() {
  local name cap free status dev type rc f

  while read -r name cap free; do
    check_space "$name" "$cap" "$free"
    # Also catches read, write and checksum errors on a pool that is still online
    status=$(zpool status -x "$name" 2>&1) || true
    if [[ $status != "pool '$name' is healthy" ]]; then
      echo "$status"
      problem "pool-$name" "ZFS found a problem with $name" "Run: zpool status -v $name"
    fi
  done < <(zpool list -Hp -o name,capacity | while read -r name cap; do
    echo "$name $cap $(zfs list -H -o available "$name")"
  done)

  read -r cap free < <(df --output=pcent,avail -h /boot | tail -n 1)
  check_space /boot "${cap%\%}" "$free"

  # Each line looks like: /dev/nvme0 -d nvme # /dev/nvme0, NVMe device
  while read -r dev _ type _; do
    rc=0
    smartctl --quietmode=silent --nocheck=standby -H -A -d "$type" "$dev" || rc=$?
    # Bits 3 and 4: the disk says it's failing, or an attribute is past its limit.
    # The others include USB sticks that can't report their health.
    if (( rc & 24 )); then
      problem "smart-$dev" "$dev may be failing" "Back up now, then run: sudo smartctl -a $dev"
    elif (( rc & 7 )); then
      echo "Couldn't read the health of $dev"
    fi
  done < <(smartctl --scan)

  # Forget solved problems, so they notify right away if they come back
  for f in "$STATE_DIRECTORY"/*; do
    [[ -e $f ]] || continue
    [[ " ${active[*]} " == *" ${f##*/} "* ]] || rm -- "$f"
  done
}

case "${1:-}" in
  check) check ;;
  test) notify "Disk alerts work" "This is a test. Nothing is wrong." ;;
  *)
    echo "usage: disk-alerts check|test" >&2
    exit 2
    ;;
esac
