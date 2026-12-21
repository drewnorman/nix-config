# shellcheck shell=bash
# Executed by the initrd after LVM activation, before sysroot.mount.
set -euo pipefail

fail() {
  echo "Btrfs rollback: $*; inspect subvolid=5 on /dev/vg/nixos" >&2
  exit 1
}

subvolume() {
  [[ ! -L $1 && -d $1 ]] && btrfs subvolume show "$1" >/dev/null
}

blank() {
  subvolume "$1" && [[ $(btrfs property get -ts "$1" ro) == ro=true ]]
}

# Only a direct snapshot of the verified blank can be the new side of
# an interrupted exchange. Never parse names from 'subvolume list'.
from_blank() {
  local parent uuid
  uuid=$(btrfs subvolume show root-blank | sed -n 's/^[[:space:]]*UUID:[[:space:]]*//p') || return 1
  parent=$(btrfs subvolume show "$1" | sed -n 's/^[[:space:]]*Parent UUID:[[:space:]]*//p') || return 1
  [[ $uuid =~ ^[0-9a-f-]{36}$ && $parent == "$uuid" ]]
}

mkdir -p /mnt
mount -t btrfs -o subvolid=5 /dev/vg/nixos /mnt
trap 'cd /; umount /mnt' EXIT
cd /mnt

subvolume nix || fail "invalid nix subvolume"
subvolume persist || fail "invalid persist subvolume"
if [[ -e root || -L root ]]; then
  subvolume root || fail "invalid root"
  current=$(btrfs inspect-internal rootid root)
  [[ $current =~ ^[0-9]+$ ]] || fail "invalid root ID"
else
  current=
fi

if [[ ! -e root-blank && ! -L root-blank && -n $current ]] && blank root/root-blank; then
  echo "Recovering nested root-blank at the Btrfs top level"
  btrfs subvolume snapshot -r root/root-blank root-blank
fi
blank root-blank || fail "missing or invalid read-only root-blank"

# The reserved slot names the old root by ID. Before exchange it holds a
# staged snapshot. Afterwards it holds that old root, possibly partly pruned.
shopt -s nullglob
slots=(.root-rollback-*)
if ((${#slots[@]})); then
  ((${#slots[@]} == 1)) && [[ -n $current ]] || fail "ambiguous rollback state"
  slot=${slots[0]}
  [[ $slot =~ ^\.root-rollback-[0-9]+$ ]] || fail "invalid rollback name"
  subvolume "$slot" || fail "invalid rollback slot"
  if [[ $slot == ".root-rollback-$current" ]] && from_blank "$slot"; then
    # A staged root was never booted. Recreate it from the known source.
    btrfs subvolume delete --commit-after "$slot"
  elif [[ $slot == ".root-rollback-$(btrfs inspect-internal rootid "$slot")" ]] && from_blank root; then
    btrfs subvolume delete --recursive --commit-after "$slot"
  else
    fail "unrecognized rollback slot"
  fi
fi

# Older initrds could leave root absent. Snapshot creation itself publishes
# a complete subvolume if there is no existing root to exchange.
if [[ -z $current ]]; then
  btrfs subvolume snapshot root-blank root || fail "cannot restore missing root"
else
  slot=.root-rollback-$current
  btrfs subvolume snapshot root-blank "$slot" || fail "cannot stage root; check free metadata space"
  subvolume "$slot" || fail "missing replacement snapshot"
  [[ $(btrfs property get -ts "$slot" ro) == ro=false ]] || fail "replacement is read-only"
  from_blank "$slot" || fail "invalid replacement snapshot"
  mv --exchange --no-copy -T root "$slot" || fail "root exchange failed"
  [[ $(btrfs inspect-internal rootid "$slot") == "$current" ]] || fail "unexpected retired root ID"
  btrfs subvolume delete --recursive --commit-after "$slot" || fail "retired root cleanup failed"
fi
cd /
umount /mnt
trap - EXIT
