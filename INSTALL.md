# Installation

## ThinkPad X1 Carbon Gen 9 (`x1c-g9`)

This flake output targets the ThinkPad. It assumes the encrypted LUKS, LVM, BTRFS, and swap layout has already been
created, with opt-in persistence for both system state and Drew's home.

### Storage preparation

The NixOS configuration expects `/dev/vg/nixos` to contain
the BTRFS subvolumes and `/dev/vg/nixos-swap` to be available as low-priority
disk swap. ZRAM is enabled by the NixOS configuration and is preferred for
normal memory pressure.

Create the root, Nix store, persistence, and blank root subvolumes from the
BTRFS top level before mounting the install target. The `root-blank` snapshot
must be a sibling of `root`, not nested inside it, because the initrd rollback
service mounts the BTRFS top level and restores `root` from `root-blank` on
each boot.

```sh
cryptsetup open /dev/disk/by-uuid/00000000-0000-0000-0000-000000000000 crypted
vgchange -ay vg

mount -o subvol=/ /dev/vg/nixos /mnt
btrfs subvolume create /mnt/root
btrfs subvolume create /mnt/nix
btrfs subvolume create /mnt/persist
mkdir -p /mnt/root/{boot,nix,persist}
btrfs subvolume snapshot -r /mnt/root /mnt/root-blank
umount /mnt
```

### Recovering an interrupted root rollback

The initrd requires a successful rollback before mounting the system root.
It checks the sibling subvolumes and read-only blank, including recovery
from a read-only `root/root-blank` when the sibling is absent. It stages a
writable snapshot as `.root-rollback-<old-root-ID>`, checks its parent UUID,
then atomically exchanges the two names. Recursive deletion of the retired
root and its nested subvolumes is a separate, committed operation. Nothing
under the ephemeral root is a backup.

A failed snapshot leaves the current root in place. After interruption,
retry the **new** generation first. If the suffix matches the current root
ID, the slot should be a snapshot of the blank. If it matches the slot's
own ID, `root` should be the new snapshot. The initrd cleans up a recognized
slot and starts fresh. A missing root with no slot can be recreated directly
from the blank. Unexpected layouts stop the boot for inspection.

Hold Space during startup for systemd-boot. A previous known-good NixOS
entry can revert the initrd when the layout is normal. Older initrds delete
root first, ignore rollback slots and cannot repair the filesystem. Booting
one with a slot present can leave private data behind or make the slot
ambiguous. Selecting a generation never restores lost data.

For persistent errors, boot trusted NixOS installer media. As root, unlock
and activate the volume if necessary, then inspect it offline. Use an empty
mount point. `nologreplay` avoids tree-log replay during read-only inspection.

```sh
cryptsetup open /dev/disk/by-uuid/00000000-0000-0000-0000-000000000000 crypted
vgchange -ay vg
mount -o ro,nologreplay,subvolid=5 /dev/vg/nixos /mnt
btrfs filesystem usage /mnt
btrfs subvolume list -puq /mnt
btrfs subvolume show /mnt/root
btrfs subvolume show /mnt/root-blank
btrfs property get -ts /mnt/root-blank ro
umount /mnt
```

Check IDs, parent UUIDs, paths, read-only flags and metadata space before
any write. Inspect any slot and legacy blank individually. If the blank is
lost or untrusted, restore a known clean read-only snapshot or recreate it
from an independently verified empty installation skeleton. Never snapshot
a populated root as the blank. If a slot is ambiguous, preserve it offline
and verify its identity before moving it out of the reserved namespace
on a writable top-level mount. Resolve space or device errors first.
Unmount before retrying. Account for any quarantined private data after
recovery. Never delete `nix`, `persist` or a candidate blank to free space.

### Mounts

```sh
mount -o subvol=root,compress=zstd,noatime /dev/vg/nixos /mnt
mkdir -p /mnt/{boot,nix,persist}
mount -o subvol=nix,compress=zstd,noatime /dev/vg/nixos /mnt/nix
mount -o subvol=persist,compress=zstd,noatime /dev/vg/nixos /mnt/persist
mount /dev/disk/by-uuid/0000-0000 /mnt/boot
swapon /dev/vg/nixos-swap
```

### Restore the SOPS identity before installing

Run the storage and key installation commands as root in the installer. Use
the repository root as the working directory. The tracked encrypted secrets
supply Drew's password hash and PAM U2F mapping during activation. The target
machine must already be able to decrypt them when you run `nixos-install`.

```sh
install -d -m 700 -o 1000 -g 100 /mnt/persist/home/drew
install -d -m 700 /mnt/persist/etc/sops/age
machine_key=/mnt/persist/etc/sops/age/keys.txt
```

**Existing key.** If the mounted persistence volume already contains the
machine key, proceed to verification. For a fresh volume, restore the private
age identity from your backup, substituting its actual location.

```sh
install -m 600 /path/to/backup/keys.txt "$machine_key"
```

**Lost machine key.** With an empty target key path, generate a replacement
and print its public recipient.

```sh
age-keygen -o "$machine_key"
chmod 600 "$machine_key"
age-keygen -y "$machine_key"
```

In the checkout used for installation, replace the machine's `age` recipient in
`.sops.yaml` with that public value. Keep the existing PGP recipients. With
an enrolled YubiKey connected, run the following as the user whose GPG keyring
contains the recipient public keys. Confirm the displayed change swaps only the
machine recipient. Save the recipient rule and both updated files together for future rebuilds.

```sh
gpg --card-status
sops updatekeys secrets/x1c-g9.yaml
sops updatekeys secrets/x1c-g9-displays.yaml
```

**Verify either path before installing.** As root, use a temporary empty home,
disable the GPG executable and pass only the target age identity. Proceed only
if decryption succeeds. The plaintext is discarded.

```sh
(
  set -eu
  verify_home=$(mktemp -d)
  trap 'rmdir "$verify_home" 2>/dev/null || true' EXIT
  for file in secrets/x1c-g9.yaml secrets/x1c-g9-displays.yaml; do
    env -i HOME="$verify_home" PATH="$PATH" SOPS_GPG_EXEC=false \
      SOPS_AGE_KEY_FILE="$machine_key" sops decrypt "$file" >/dev/null
  done
)
```

### Install

```sh
nixos-install --flake .#x1c-g9
```

### First boot checks

After the first successful NixOS boot, confirm the shared ESP still has the
expected boot entries, ZRAM is active, and the NixOS disk swap LV is available:

```sh
sudo efibootmgr -v
bootctl status
free -h
zramctl
swapon --show
```

### Optional FIDO2 disk unlock

If the existing LUKS volume still needs FIDO2 enrollment, enroll the YubiKey
after first boot.

```sh
sudo systemd-cryptenroll --fido2-device=auto /dev/disk/by-uuid/00000000-0000-0000-0000-000000000000
```

### Rebuilding

```sh
just switch
```

The direct fallback command is:

```sh
sudo nixos-rebuild switch --flake .#x1c-g9
```

### Existing installations adding KiCad persistence

Before the first switch that adds KiCad bind mounts, quit KiCad and run
`scripts/migrate-kicad.sh --check` as Drew. If the source directories are
present and there are no conflicts, run `scripts/migrate-kicad.sh --apply`.
It copies missing trees under `/persist`, verifies their contents and leaves
the originals in place. Resolve any differences before switching or rebooting.
Fresh installations do not need this migration.
