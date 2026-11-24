#!/usr/bin/env bash
# Moves nixAir's ZFS datasets under an encrypted parent, mpool/crypt
# (AES-256-GCM, passphrase asked in the initrd). Run as root, one phase at a
# time:
#
#   create  mpool/crypt (asks the passphrase twice), mpool/crypt/{local,safe},
#           an empty root with its @blank snapshot and an empty tmp.
#   copy    snapshots @crypt-1 of arch-backup, nix and persist and copies them
#           in; runs while you work (arch-backup and nix are the big ones).
#   final   after `nixos-rebuild boot` with the new dataset names: copies what
#           nix and persist gained since @crypt-1 (@crypt-2). Reboot right
#           after it: whatever is written to /persist later is not copied.
#   merge   instead of `final`, when the new config was switched to rather than
#           only booted (see below).
#   status  what exists so far.
#
# Nothing old is touched: mpool/local and mpool/safe stay as they are, and the
# older boot entries still use them, until they are destroyed by hand once the
# encrypted system has booted.
#
# Already ran: copied on 2026-11-23 (create, copy, merge); the old mpool/local,
# mpool/safe, the generations booting from them and arch-backup@crypt-1 were
# dropped on 2026-11-24. Kept as the record of how the move was done; a fresh
# install gets mpool/crypt from disko.nix instead.
set -euo pipefail

new=mpool/crypt
copied=(safe/arch-backup local/nix safe/persist)

# move SEND-ARGS... -- RECEIVE-ARGS...: zfs send piped into zfs receive.
move() {
  local sends=() receives=()
  while [ "$1" != -- ]; do sends+=("$1"); shift; done
  shift
  receives=("$@")
  if command -v pv > /dev/null; then
    zfs send "${sends[@]}" | pv | zfs receive "${receives[@]}"
  else
    zfs send -v "${sends[@]}" | zfs receive "${receives[@]}"
  fi
}

case ${1:-status} in
  create)
    zfs create -o encryption=aes-256-gcm -o keyformat=passphrase -o keylocation=prompt \
      -o mountpoint=none -o canmount=off "$new"
    zfs create -o mountpoint=none -o canmount=off "$new/local"
    zfs create -o mountpoint=none -o canmount=off "$new/safe"
    zfs create -o mountpoint=legacy "$new/local/root"
    zfs snapshot "$new/local/root@blank"
    zfs create -o mountpoint=legacy -o quota=16G -o sync=disabled -o redundant_metadata=none "$new/local/tmp"
    zfs list -r -o name,encryption,keystatus,mountpoint "$new"
    ;;
  copy)
    for ds in "${copied[@]}"; do
      echo "== mpool/$ds"
      zfs snapshot "mpool/$ds@crypt-1"
      move "mpool/$ds@crypt-1" -- -u -o mountpoint=legacy "$new/$ds"
    done
    zfs list -r -o name,used,encryption "$new"
    ;;
  final)
    for ds in local/nix safe/persist; do
      echo "== mpool/$ds (since @crypt-1)"
      zfs snapshot "mpool/$ds@crypt-2"
      move -i "mpool/$ds@crypt-1" "mpool/$ds@crypt-2" -- -u -F "$new/$ds"
    done
    echo "Done: reboot now, and type the passphrase at the prompt."
    ;;
  merge)
    # Instead of `final` when the new config was switched to (not only booted)
    # after `copy`: /persist and most of its bind mounts already run from the
    # encrypted persist, so that one is kept as it is (a rollback to @crypt-1
    # would lose what was written to it since), and only the paths still bind-
    # mounted from the old persist are copied over. /nix is still the old one
    # and the encrypted one is untouched, so it gets the usual incremental copy.
    echo "== mpool/local/nix (since @crypt-1)"
    zfs snapshot mpool/local/nix@crypt-2
    move -i mpool/local/nix@crypt-1 mpool/local/nix@crypt-2 -- -u -F "$new/local/nix"
    awk '{ for (i = 1; i <= NF; i++) if ($i == "-") { print $(i + 2), $5 } }' /proc/self/mountinfo |
      while read -r source path; do
        [ "$source" = mpool/safe/persist ] || continue
        echo "== $path (old persist -> /persist$path)"
        if [ -d "$path" ]; then
          rsync -aHAX --delete "$path/" "/persist$path/"
        else
          cp -a "$path" "/persist$path"
        fi
      done
    echo "Done: reboot now, and type the passphrase at the prompt."
    ;;
  status)
    zfs list -r -o name,used,encryption,keystatus,mountpoint mpool
    zfs list -t snapshot -o name,used -r mpool
    ;;
  *)
    echo "usage: $0 create|copy|final|merge|status" >&2
    exit 2
    ;;
esac
