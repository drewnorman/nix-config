# NixOS Configuration

This repository contains the [NixOS](https://nixos.wiki/wiki/NixOS) and
[Home Manager](https://nixos.wiki/wiki/Home_Manager) configuration for my
ThinkPad X1 Carbon Gen 9. Requires [Nix Flakes](https://nixos.wiki/wiki/Flakes).

## Hosts

- `x1c-g9`: laptop replacement for the current Arch install.
  - Hostname: `x1c-g9`
  - Encrypted BTRFS root
  - Blank `root-blank` snapshot restored to `/` on every boot
  - Opt-in system persistence under `/persist`
  - Opt-in Home Manager persistence under `/persist/home/drew`

Install or rebuild with the repo shortcut:

```sh
just switch
```

The direct fallback command is:

```sh
sudo nixos-rebuild switch --flake .#x1c-g9
```

See [INSTALL.md](./INSTALL.md) for the BTRFS subvolume layout and fresh install
commands.

See [Whonix KVM](./docs/whonix-kvm.md) for the verified, locked-down Whonix
import and operating procedure.

See [Development environments](./docs/development.md) for project shells and
Neovim recovery.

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
