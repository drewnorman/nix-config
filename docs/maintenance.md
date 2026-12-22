# Workstation maintenance

Run the [just recipes](../justfile) from the repository root on `x1c-g9`.
Start with [diagnostics](#diagnose-a-problem) for a running system or
[offline recovery](../INSTALL.md#recovering-an-interrupted-root-rollback)
if the initrd cannot mount the root filesystem.

## Check a change

Review `git status --short` and `git diff` first. A Git-backed flake includes
edits to tracked files but omits new untracked files. Add intended new files
before testing. Keep private keys, decrypted configuration and diagnostic
captures outside the checkout. Use `just install-hooks` to set the local
Git hooks path to `.githooks` for Conventional Commits.

| Command | What it does |
| --- | --- |
| `just check-privacy` | Scans the index and tracked working files before a build. |
| `just check-publish` | Scans every committed tree and commit identity in the outgoing range. |
| `just fmt` | Rewrites files with [treefmt](../treefmt.nix). Review the diff. |
| `just check-fmt` | Builds the formatting check without rewriting the checkout. Markdown needs a separate link and example review. |
| `just lint` | Runs [static checks and helper regressions](../tests/lint.nix), including Sway validation and AGS type checking. |
| `just check` | Runs `nix flake check`, including host checks declared in [flake.nix](../flake.nix). |
| `just test-build` | Builds the host system without creating a result link or activating it. `just build` is the `nh` build alternative. |
| `just check-desktop` | Runs the separate [desktop integration suite](../tests/ags-desktop.nix) with both themes, headless Sway, private buses and synthetic audio. |

Use the checks relevant to the change. For a full pass, run all five commands
below. They can download dependencies, build packages and run disposable VMs.
Stop on failure.

```sh
just check-fmt &&
just lint &&
just check &&
just test-build &&
just check-desktop
```

If the flake check reports zero checks or coverage is unclear, query the
actual host outputs. This Bash example lists and builds all of them, including
the [normal and interrupted Btrfs rollback tests](../tests/btrfs-rollback.nix).
Nix can reuse an existing successful result.

```bash
(
  set -euo pipefail
  names=$(nix eval --no-update-lock-file --json .#checks.x86_64-linux --apply builtins.attrNames |
    jq -er '.[] | ".#checks.x86_64-linux.\(.)"')
  mapfile -t checks <<<"$names"
  printf '%s\n' "${checks[@]}"
  nix build --no-update-lock-file --no-link "${checks[@]}"
)
```

## Before publication

Run `just check-privacy` after staging the intended files and before importing
the flake. The [scanner](../scripts/check-privacy.py) resolves its tools from
the locked Nixpkgs input without copying the checkout into the Nix store.
It checks the index and tracked working files independently. Untracked files
are outside its scope. Keep private files and captures outside the repository.

After committing, verify the local upstream reference against the intended
remote. Run `just check-publish` for `origin/master..HEAD` or pass another
verified ancestor. Use `just check-publish full` to audit all history reachable
from `HEAD`, including a replacement history with a different root. These
commands read local Git data only and never push. The history check requires
a clean tracked tree, checks both author and committer for GitHub noreply
addresses and includes intermediate versions, even when later removed.

Both commands run Gitleaks on text, check for common workstation identifiers
and verify the flat encrypted field format under `secrets/`. They suppress
matched lines. Review the diff, file names, binary assets and unusual network
or identity details separately. The format check does not prove decryption.
Stop on findings and inspect them privately. Publishing a cleanup commit
alone leaves earlier versions accessible. Publish only the reviewed branch
and keep backup and safety references local.

## Update inputs

**Changes `flake.lock`.** Choose one command. Start with a clean tracked
lockfile, including the index. Keep unrelated configuration edits separate
so the candidate comparison is easy to interpret.

| Command | Inputs to update |
| --- | --- |
| `just update-system` | `nixpkgs` |
| `just update-system nixpkgs home-manager` | The named root inputs together |
| `just update-codex-desktop` | `codex-desktop-linux` |

The [update script](../scripts/update-system.sh) serializes updates, checks the
input names, prints browser and kernel versions, builds all declared checks
and the host, then compares it with the running system using the pinned
`nvd`. It restores the original lockfile on failure or handled interruption.
After a hard kill or loss of power, inspect the lockfile before continuing.

On success, review `git diff -- flake.lock` and the system comparison. Run
`just check-desktop` separately for desktop or dependency changes. Commit only
the intended update. The recipe leaves activation and reboot to the operator.
To reject the proposal, first confirm the unstaged lockfile diff contains only
that update. **`git restore --worktree -- flake.lock` discards those edits.**

## Compare and activate

**First switch to private workstation settings.** While the original revision
is available, [prepare private development settings](private-development.md)
and [verify all three SOPS files](../secrets/README.md#verification) before
activation. Run the isolated machine-key check as root. Keep the previous
generation and private backups until Git, SSH, project discovery and the two
[Firefox mappings](desktop.md#firefox-personal-and-work) have been verified.
Keep migration and activation logs private because old links may contain
profile directory names.

Before changing the system, record the current generation and a bootable
fallback. These commands only inspect state.

```sh
nh os info
readlink /nix/var/nix/profiles/system
readlink -f /run/booted-system /run/current-system /nix/var/nix/profiles/system
```

The booted path identifies the last boot, the current path the running
configuration, and the profile the selected generation. They can differ after
a switch or a boot-only deployment. Check kernel and initrd changes in
`just doctor`.

**Build and compare without activating** from Fish. The comparison uses the
same pinned package as the update script.

```fish
set candidate (nix build --no-link --no-update-lock-file --print-out-paths \
    .#nixosConfigurations.x1c-g9.config.system.build.toplevel)
and nix run --no-update-lock-file .#nixosConfigurations.x1c-g9.pkgs.nvd -- \
    diff /run/current-system "$candidate"
```

If the candidate path equals `readlink -f /run/current-system`, that system
is already active. Otherwise review the source diff as well as package
changes. Check affected services, Home Manager activation hooks and any
migration or [persistence](#audit-persistence) requirements before proceeding.

| Privileged action | When to use it |
| --- | --- |
| `just switch` | Apply the checkout now and make it the boot default. This runs `nh os switch .` and may reload or restart services. |
| `just boot` | Prepare the next boot without switching the running session. Useful for initrd changes after verifying a fallback. |

Run the chosen recipe as Drew from a terminal and authenticate when prompted.
The direct switch fallback is `sudo nixos-rebuild switch --flake .#x1c-g9`.
Home Manager runs as part of NixOS activation. An existing application may
keep old settings until reopened. Save work before any restart, logout or
reboot. For a boot-only change, verify the selected boot entry and fallback
with `sudo bootctl list` before rebooting.

After activation, repeat the generation checks, run `just doctor` and verify
the affected behavior. If activation failed partway through, inspect the
reported unit and the actual profile and current paths before retrying.

## Return to a working generation

- **Running system still usable.** Find a known-good generation with
  `nh os info`. Substitute its number for `N` in `nh os rollback --dry --to N`.
  Review the target, then use `nh os rollback --ask --to N` to change the
  system with elevated privileges. Expect service changes as with a switch.
  Recheck the active paths and health afterward.
- **System cannot start, storage layout normal.** Hold Space at startup for
  systemd-boot and select a known-good entry. Confirm the booted generation
  before repairing the checkout and rebuilding.
- **Root rollback failed or was interrupted.** Retry a generation with the
  slot-aware recovery logic first. Follow the [offline inspection procedure](../INSTALL.md#recovering-an-interrupted-root-rollback)
  before any disk writes if it fails again.

A generation change leaves the checkout, databases, browser profiles and
other mutable data in their current state. Reconcile the source before the
next switch. The [host](../hosts/x1c-g9/configuration.nix) limits systemd-boot
to five configurations and runs weekly garbage collection with a 14-day age
cutoff. Check which fallbacks actually remain.

## Audit persistence

On each boot the [initrd](../modules/nixos/btrfs-impermanence.nix) replaces
`root` from a clean read-only snapshot. The sibling `nix` and `persist`
subvolumes survive. Selected files under home survive through explicit
mounts or links into `/persist/home/drew`. Some state, including the machine
age identity, lives directly under `/persist`. **Loss of this disk can lose
all of these copies. Keep independent backups of irreplaceable data.**

Run `just persistence-audit` before a reboot or a persistence change. It
evaluates the checkout and compares declarations with live mounts, links
and shallow directory metadata. Unactivated edits can explain differences.
The [audit](../scripts/persistence-audit.py) does not validate application
contents or prove that every file worth saving is covered.

| Finding | What to do |
| --- | --- |
| Missing or incorrect mount/link (exit 1) | Defer reboot. Verify the mount source and preserve any data in the uncovered path. |
| Inaccessible path or unavailable inspection (exit 2) | Resolve the access or evaluation problem before drawing conclusions. |
| Possibly ephemeral application state | Decide whether the application needs the data after reboot. Caches may be disposable. |
| Undeclared entry under `/persist` | Review ownership and history. Leave it intact until its purpose is known. |

For a new application, check [common home paths](../home/drew/modules/persistence.nix)
and the owning module's `home.persistence` declarations. Quit the application
before migrating existing files. Verify the intended destination, preserve
both sides of any conflict and verify copies before activating a new mount.
A mount can hide the original directory immediately. Rerun the audit and
check the application before rebooting. See the [KiCad migration](../INSTALL.md#existing-installations-adding-kicad-persistence)
for an application-specific example.

## Diagnose a problem

Start with `just doctor`. This [read-only report](../scripts/workstation-doctor.py)
includes an evaluated persistence summary. Read each section even if the
command succeeds. An unavailable check or limited journal access leaves a
gap. Inspect logs locally and redact private data before sharing.

| Symptom | First checks |
| --- | --- |
| Failed unit or incomplete activation | `systemctl --failed`, `systemctl --user --failed`, then `journalctl -b -u home-manager-drew.service` for Home Manager. Use `journalctl --user -b -u ags.service` for the bar. |
| Unexpected reboot indication | Compare the booted and active kernel and initrd in the report. A newer active generation alone does not require a reboot. |
| Missing display or USB-C trouble | Check `kanshictl status`, the user units and the report's recent kernel warnings. Avoid sharing raw output descriptions or private display templates. |
| Local development URL fails | Check the user socket, route publisher and proxy, then [project routing](development.md#diagnose-a-missing-route). |
| Microphone or virtual camera missing | Check the [OBS routing and kernel guidance](obs-virtual-devices.md) before changing defaults. |
| Storage pressure or errors | Check `df -h / /nix /persist`, device error counters and scrub status. All three mounts share capacity. For detailed data and metadata usage, `sudo btrfs filesystem usage /` is a privileged inspection. |

### AGS Inhibit portal warning

GDK can log `Cannot get portal org.freedesktop.portal.Inhibit version` once
when AGS starts. The NixOS Sway module deliberately sets
`org.freedesktop.impl.portal.Inhibit=none` in
`/etc/xdg/xdg-desktop-portal/sway-portals.conf`. The GTK backend can report
success without preventing idle under Sway. Leaving this portal disabled
lets Firefox fall back to Wayland idle inhibition.

[Keep Awake](../home/drew/config/ags/services/session.ts) uses
`systemd-inhibit` and [Presentation](../home/drew/scripts/presentation.py)
calls logind directly. A single startup warning needs no action. If it
repeats during one run or the screen locks unexpectedly, inspect
`journalctl --user -b -u ags.service` and check `systemd-inhibit --list`
for an idle and sleep block while the relevant control is active.

### Storage and hardware

Inspect scheduled work with `systemctl list-timers --all fstrim.timer btrfs-scrub@-.timer`.
The monthly scrub of `/` covers the shared filesystem. Scrub progress and
persistent timer state survive root replacement. Weekly TRIM is separate.
A status query does not start maintenance. Investigate device errors before
attempting repairs. ZRAM takes priority over disk swap, visible in
`swapon --show` and `zramctl`.

The host enables fwupd. Treat firmware installation as separate maintenance
with AC power, saved work, recovery access and time for a possible reboot.
A successful NixOS build says nothing about pending firmware or NVMe SMART
health.

### Power and temperature

TLP follows the charger automatically. Expect firmware `performance` and
CPU energy preference `balance_performance` on AC, then `balanced` and
`balance_power` on battery. Boost stays available on both, with no additional
CPU cap. The ThinkPad start threshold is disabled and the ceiling is 100%.

For high temperatures, compare `x86_pkg_temp`, fan speed and the change in
package throttle time under a known workload and after it subsides. A brief
peak or a cumulative counter alone cannot establish sustained throttling.
Keep the platform's thermal protections enabled.

### Measure desktop activity

From Sway, `just baseline 30` first evaluates the checkout and builds the
system, then samples the AGS service for 30 seconds. The [script](../scripts/workstation-baseline.sh)
writes JSON to stdout and evaluation/build timing to stderr. For a compact
view without saving the full inventory, use the following pipeline.

```sh
just baseline 30 | jq '.live | {ags, stableOutputs: (.outputs.start == .outputs.end)}'
```

Compare repeated samples with the same monitor layout, power source, popup
state and similar application workload. Record session and service age.
Discard intervals with a service restart or layout change. CPU is a percentage
of one core and memory covers the whole service cgroup. Keep build timings
separate from desktop usage and record cache conditions. Store any full
captures privately outside Git.
