# ThinkPad X1 Carbon Gen 9

`x1c-g9` is my everyday NixOS workstation. One flake builds the operating
system and Drew's Home Manager configuration, including the Sway desktop,
AGS bar, Fish and tmux sessions, and rootless Podman development environment.

**The root filesystem is replaced on every boot.** The Nix store and
selected system and home data survive on separate Btrfs subvolumes inside
the same encrypted volume. [Check persistence](docs/maintenance.md#audit-persistence)
before rebooting with new application data. Keep independent backups.

## Where to start

| Task | Guide |
| --- | --- |
| Install, reuse existing storage or recover a failed boot | [Installation and recovery](INSTALL.md) |
| Check a change, update inputs, diagnose a problem or roll back | [Workstation maintenance](docs/maintenance.md) |
| Launch projects, use development shells, recover Neovim or diagnose local routes | [Development](docs/development.md) |
| Set up meeting audio and video | [OBS virtual camera and microphone](docs/obs-virtual-devices.md) |
| Import and operate isolated guests | [Whonix on KVM](docs/whonix-kvm.md) |
| Restore the machine identity or manage recovery recipients | [Secrets bootstrap](secrets/README.md) |

From `~/code/personal/nix-config`, use `just --list` for the available
[recipes](justfile). Start with `just doctor` for health or `just test-build`
to build without activating. **`just switch` applies the configuration to
the running system** and may restart services. [Compare the candidate](docs/maintenance.md#compare-and-activate)
before switching.

## Where to make a change

[flake.nix](flake.nix) assembles `nixosConfigurations.x1c-g9`, passes the
shared [display layout](hosts/x1c-g9/displays.nix) to both layers and uses
the host package set for Home Manager. Edit the owning source and rebuild
the host. Activation updates links to generated files in the immutable Nix
store.

| Source | Owns |
| --- | --- |
| [Host configuration](hosts/x1c-g9/) | Hardware, boot, networking, power, PipeWire, system packages and display profiles |
| [NixOS modules](modules/nixos/) | Root rollback, system persistence, authentication, D-Bus discovery, local AI and virtualization |
| [Home entry point](home/drew/home.nix) and [user modules](home/drew/modules/) | User packages, shell, editor, containers and per-application persistence |
| [Desktop modules](home/drew/modules/desktop/) | Sway, AGS, themes, browser integration and graphical user services |
| [Application sources](home/drew/config/) and [user helpers](home/drew/scripts/) | Keybindings, AGS widgets, app settings and packaged commands |
| [Development shells](development-shells.nix), [maintenance scripts](scripts/) and [tests](tests/) | Project toolchains, workstation checks and regression coverage |

## Clipboard history

History starts off. Click the clipboard icon just left of Session and choose
**Start clipboard history** to keep new copies of plain text and images.
The clipboard icon has a slash when history is off. The slash disappears
on every display while history is on.
Choose **Open history** or press **Alt+V** to search. Enter copies the selected
original back to the clipboard, and Escape cancels. Opening the picker never
starts history or imports the previous clipboard.

**Copied passwords, client data and screenshots can appear in history.**
Applications do not always mark secrets. The watcher skips offers with the
KDE password-manager hint, including `wl-copy --sensitive`. Stop history before
copying anything sensitive. The primary selection and Whonix guest clipboards
are outside this workflow.

- **Clear history** erases the list and continues collecting new copies.
- **Stop and erase** removes the list and turns history off. Manual lock, idle
  lock, pre-sleep lock and Sway logout do the same. Unlock leaves history off.
- These actions leave the current clipboard alone. A copied secret can still
  be pasted while its owner is serving it.

The user service owns a private directory under `$XDG_RUNTIME_DIR`. It keeps
up to 100 distinct entries and 64 MiB of content and previews. It skips items
over 16 MiB and images over 32 megapixels. The picker searches the first 512
characters of UTF-8 text and the format and dimensions of PNG, JPEG, GIF and
WebP images. Previews use the first frame. Wofi's normal cache is disabled.
