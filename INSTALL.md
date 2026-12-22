# Installation

## ThinkPad X1 Carbon Gen 9 (`x1c-g9`)

Use trusted NixOS installer media booted in UEFI mode and a trusted copy of
the intended checkout, including its lockfile and all three encrypted files.
Verify the revision before starting. This guide assumes the LUKS
container, LVM volumes, Btrfs filesystem, swap and shared EFI system partition
(ESP) already exist. It does not partition or format a disk.

- **Boot failure or interrupted rollback** — start with [recovery](#recovering-an-interrupted-root-rollback).
- **Installation or reinstall** — follow the storage checks below. Back up
  irreplaceable data and verify access to recovery keys before any writes.
- **Routine rebuild or generation rollback** — see [maintenance](docs/maintenance.md).

### Storage preparation

Use Bash as root in the installer unless indicated otherwise. Run each step
separately and **stop at any error or unexpected result**. Check the installer
for `cryptsetup`, LVM, Btrfs tools, GNU find, `nixos-install`, age and SOPS.
Recovery with a YubiKey also needs GnuPG, smartcard access and the recipient
public keys. Installed workstation packages may be absent on the installer.

**Inspect first.** Compare the LUKS and ESP UUIDs with
[hardware-configuration.nix](hosts/x1c-g9/hardware-configuration.nix).
Check the disk, sizes and mount points. Use an empty, unmounted `/mnt`.
Do not use these device paths on a different layout or format the shared ESP.

```bash
lsblk -o NAME,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINTS
ls -la /mnt
read -r -p 'Verified LUKS UUID: ' luks_uuid
read -r -p 'Verified ESP UUID: ' esp_uuid
```

**Unlock and activate** only if needed. These operations change the
installer's device mappings. Confirm that `vg` belongs to the intended
decrypted device and that the NixOS filesystem is offline before mounting it.

```bash
cryptsetup open "/dev/disk/by-uuid/${luks_uuid:?}" crypted
vgchange -ay vg
lvs -o vg_name,lv_name,lv_size,devices
lsblk -o NAME,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINTS
```

Expect Btrfs on `/dev/vg/nixos` and swap on `/dev/vg/nixos-swap`. For recovery,
return to [offline inspection](#recovering-an-interrupted-root-rollback) now.

### Choose the installation path

Inspect the top level read-only before choosing either path.

```bash
mount -o ro,nologreplay,subvolid=5 /dev/vg/nixos /mnt
ls -la /mnt
btrfs subvolume list -puq /mnt
umount /mnt
```

**Reuse an existing layout.** Verify the sibling subvolumes `root`, `nix`,
`persist` and a trusted read-only `root-blank` with the
[recovery checks](#recovering-an-interrupted-root-rollback). Stop for any
rollback slot, missing or unexpected layout, or uncertain blank. Save anything
needed from the current root before boot. Skip creation and go to [mounts](#mounts).

**Fresh, empty Btrfs filesystem only.** The following writes create the
subvolumes and a read-only snapshot of an empty installation skeleton.
Never run this against a populated root. If interrupted, inspect again before
proceeding. Never repeat the block over a partial layout.

```bash
(
  set -eu
  mount -o subvolid=5 /dev/vg/nixos /mnt
  trap 'umount /mnt' EXIT
  entries=$(find /mnt -mindepth 1 -maxdepth 1 -printf x -quit)
  test -z "$entries"
  btrfs subvolume create /mnt/root
  btrfs subvolume create /mnt/nix
  btrfs subvolume create /mnt/persist
  mkdir /mnt/root/{boot,nix,persist}
  btrfs subvolume snapshot -r /mnt/root /mnt/root-blank
  btrfs property get -ts /mnt/root-blank ro
)
```

Expect `ro=true`. The [initrd](modules/nixos/btrfs-impermanence.nix)
restores `root` from this sibling snapshot before mounting it on every boot.

### Mounts

**Installer only, read-write.** Confirm each mount before proceeding.
Enable disk swap only if it is inactive and safe to use.

```bash
mount -o subvol=root,compress=zstd,noatime /dev/vg/nixos /mnt
mkdir -p /mnt/{boot,nix,persist}
mount -o subvol=nix,compress=zstd,noatime /dev/vg/nixos /mnt/nix
mount -o subvol=persist,compress=zstd,noatime /dev/vg/nixos /mnt/persist
mount -o fmask=0077,dmask=0077 "/dev/disk/by-uuid/${esp_uuid:?}" /mnt/boot
swapon /dev/vg/nixos-swap
findmnt -R /mnt -o TARGET,SOURCE,FSTYPE,FSROOT
```

Check that `/mnt`, `/mnt/nix` and `/mnt/persist` use the intended Btrfs
volume with filesystem roots `/root`, `/nix` and `/persist` respectively.
Verify the shared VFAT ESP at `/mnt/boot`. **Stop if any mount is wrong.**
A key written into the ephemeral root disappears at the next boot.

### Restore the SOPS identity before installing

Work from the checkout root. The [authentication module](modules/nixos/yubikey-sops.nix)
uses the machine age identity for Drew's declarative password hash and PAM
U2F mapping. [Display profiles](hosts/x1c-g9/display-profiles.nix) and
[workstation settings](hosts/x1c-g9/workstation-secrets.nix) also require it.
Keep private keys and decrypted settings outside
Git, the Nix store and diagnostic output.

```bash
test "$(findmnt -n -o FSROOT --mountpoint /mnt/persist)" = /persist &&
  machine_key=/mnt/persist/etc/sops/age/keys.txt
```

Stop if the persistence mount check fails.

**Existing key.** Check that the path is a regular root-owned file with
mode 0600, with no unexpected symlinks in the path. Preserve it and go
straight to verification. Never overwrite a key that fails to decrypt.

**Fresh persistence.** Only create missing directories. On a reused volume
inspect existing ownership and permissions before changing anything.

```bash
install -d -m 700 -o 1000 -g 100 /mnt/persist/home/drew
install -d -m 700 /mnt/persist/etc/sops/age
```

**Restore from backup.** Substitute the secure backup location. Stop if
the destination exists, even as a dangling symlink. On success skip key
generation and proceed to verification.

```bash
test ! -e "$machine_key" && test ! -L "$machine_key" &&
  install -m 600 /path/to/backup/keys.txt "$machine_key"
```

**Lost machine key.** Only if the path is absent and a working OpenPGP
recipient can [decrypt all three files](secrets/README.md#verification), generate
a replacement and print its public recipient. If neither recovery route is
available, stop.

```sh
age-keygen -o "$machine_key"
chmod 600 "$machine_key"
age-keygen -y "$machine_key"
```

In the checkout used for installation, replace the machine's `age` recipient in
`.sops.yaml` with that public value. Keep the existing PGP recipients. With
an enrolled YubiKey connected, run the following as the user whose GPG keyring
contains the recipient public keys. Confirm the displayed change swaps only the
machine recipient. Keep the recipient rule and all three updated files
together for future rebuilds. Back up the new private identity securely
outside the checkout.

```sh
gpg --card-status
sops updatekeys secrets/x1c-g9.yaml
sops updatekeys secrets/x1c-g9-displays.yaml
sops updatekeys secrets/x1c-g9-workstation.yaml
```

**Verify the machine identity before installing.** Return to the root Bash
shell where `machine_key` is set. Use a temporary empty home,
disable the GPG executable and pass only the target age identity. Proceed only
if decryption succeeds. The plaintext is discarded.

```sh
(
  set -eu
  verify_home=$(mktemp -d)
  trap 'rmdir "$verify_home" 2>/dev/null || true' EXIT
  for file in secrets/x1c-g9.yaml secrets/x1c-g9-displays.yaml secrets/x1c-g9-workstation.yaml; do
    env -i HOME="$verify_home" PATH="$PATH" SOPS_GPG_EXEC=false \
      SOPS_AGE_KEY_FILE="$machine_key" sops decrypt "$file" >/dev/null
  done
)
```

### Install

**Privileged writes.** Recheck the mounts and successful decryption of all three
files. From the trusted checkout, install the target system, system profile
and bootloader. This can update EFI boot entries.

```bash
nixos-install --flake .#x1c-g9
```

Check for errors before shutting down the installer and booting from disk.
The first boot replaces the ephemeral root. Keep a recoverable copy of the
exact revision and any recipient changes. On the installed system, keep the
checkout at `~/code/personal/nix-config` for the editor and development shells.
Restore [private development settings](docs/private-development.md#fresh-installation-or-manual-recovery)
before relying on Git, SSH or the project launcher.

### First boot checks

The first tty1 login is automatic and Fish starts Sway. Reaching the desktop
alone does not establish that credentials work. Keep recovery access until
you have confirmed authentication and the expected persistent state. See
[secrets and authentication](secrets/README.md) for the separate credentials.

Inspect the bootloader, mounts, swap and failed units. The two `sudo`
commands inspect boot state with elevated privileges. Keep their output local.

```bash
sudo bootctl status
findmnt -o TARGET,SOURCE,FSTYPE,FSROOT --mountpoint /
findmnt -o TARGET,SOURCE,FSTYPE,FSROOT --mountpoint /nix
findmnt -o TARGET,SOURCE,FSTYPE,FSROOT --mountpoint /persist
findmnt --mountpoint /boot
zramctl
swapon --show
systemctl --failed
systemctl --user --failed
sudo efibootmgr -v
```

Confirm the expected shared ESP entries, the same subvolume roots as at
installation and ZRAM at priority 100 ahead of disk swap at 10. Check that
`systemctl is-active home-manager-drew.service` reports `active`. Inspect
`journalctl -b -u rollback-btrfs-root.service` for a successful rollback
before the root mount. From the checkout, run `just persistence-audit` and
`just doctor` and review their output before relying on the new installation.

### Optional FIDO2 disk unlock

**Changes the LUKS header.** Only enroll a device if required, after
confirming the exact LUKS target and a working independent recovery
passphrase. Keep that passphrase. This step is separate from PAM U2F
and OpenPGP enrollment. In Bash, inspect the installed system again and
compare the identifier with the hardware configuration before enrollment.

```bash
lsblk -o NAME,SIZE,TYPE,FSTYPE,UUID,MOUNTPOINTS
read -r -p 'Verified LUKS UUID: ' luks_uuid
sudo systemd-cryptenroll --fido2-device=auto "/dev/disk/by-uuid/${luks_uuid:?}"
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
retry the generation with the **exchange-based initrd** first.
If the suffix matches the current root ID, the slot should be a snapshot
of the blank. If it matches the slot's own ID, `root` should be the new
snapshot. The initrd cleans up a recognized slot and starts fresh.
A missing root with no slot can be recreated directly from the blank.
Unexpected layouts stop the boot for inspection.

Hold Space during startup for systemd-boot. A previous known-good NixOS
entry can revert the initrd when the layout is normal. Initrds from
before the exchange implementation delete root first and ignore rollback
slots. Booting one with a slot present can leave private data behind or make
the slot ambiguous. Selecting a generation never restores lost data.

For persistent errors, boot trusted NixOS installer media. Follow the
[preflight and unlock steps](#storage-preparation) only. Inspect the
unmounted filesystem offline as root. The read-only mount uses `nologreplay`
to avoid tree-log replay. Skip individual queries for missing subvolumes.

```sh
mount -o ro,nologreplay,subvolid=5 /dev/vg/nixos /mnt
btrfs filesystem usage /mnt
ls -la /mnt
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

### Existing installations adding KiCad persistence

Before the first switch that adds KiCad bind mounts, quit KiCad and run
`scripts/migrate-kicad.sh --check` as Drew. If the source directories are
present and there are no conflicts, run `scripts/migrate-kicad.sh --apply`.
It copies missing trees under `/persist`, verifies their contents and leaves
the originals in place. Resolve any differences before switching or rebooting.
Fresh installations do not need this migration.
