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
| Prepare private Git, SSH and project settings before the first switch | [Private development settings](docs/private-development.md) |
| Review tracked files and outgoing Git history | [Publication checks](docs/maintenance.md#before-publication) |
| Check a change, update inputs, diagnose a problem or roll back | [Workstation maintenance](docs/maintenance.md) |
| Find keybindings, manage displays, switch themes or troubleshoot Firefox | [Sway desktop](docs/desktop.md) |
| Launch projects, use development shells, recover Neovim or diagnose local routes | [Development](docs/development.md) |
| Set up meeting audio and video | [OBS virtual camera and microphone](docs/obs-virtual-devices.md) |
| Import and operate isolated guests | [Whonix on KVM](docs/whonix-kvm.md) |
| Restore the machine identity or manage recovery recipients | [Secrets bootstrap](secrets/README.md) |

From `~/code/personal/nix-config`, use `just --list` for the available
[recipes](justfile). Start with `just doctor` for health or `just test-build`
to build without activating. **`just switch` applies the configuration to
the running system** and may restart services. [Compare the candidate](docs/maintenance.md#compare-and-activate)
before switching.

[Clipboard history](docs/desktop.md#clipboard-history) is opt-in and stored
only for the current recording session. Stop recording before copying secrets.

## Where to make a change

[flake.nix](flake.nix) assembles `nixosConfigurations.x1c-g9`, passes the
shared [display layout](hosts/x1c-g9/displays.nix) to both layers and uses
the host package set for Home Manager. Edit the owning source and rebuild
the host. Activation updates links to generated files in the immutable Nix
store. See [desktop refresh behavior](docs/desktop.md#papercolor-themes).

| Source | Owns |
| --- | --- |
| [Host configuration](hosts/x1c-g9/) | Hardware, boot, networking, power, PipeWire, system packages and display profiles |
| [NixOS modules](modules/nixos/) | Root rollback, system persistence, authentication, D-Bus discovery, local AI and virtualization |
| [Home entry point](home/drew/home.nix) and [user modules](home/drew/modules/) | User packages, shell, editor, containers and per-application persistence |
| [Desktop modules](home/drew/modules/desktop/) | Sway, AGS, themes, browser integration and graphical user services |
| [Application sources](home/drew/config/) and [user helpers](home/drew/scripts/) | Keybindings, AGS widgets, app settings and packaged commands |
| [Development shells](development-shells.nix), [maintenance scripts](scripts/) and [tests](tests/) | Project toolchains, workstation checks and regression coverage |
