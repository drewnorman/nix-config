# Whonix on KVM

This host runs Whonix as two unprivileged libvirt VMs:

```text
internet -> Whonix-Gateway (Tor) -> loopback UDP link -> Whonix-Workstation
```

The Gateway's external interface uses `passt`. The Workstation has no external
interface and can reach the network only through the Gateway. The supplied
Whonix XML also disables clipboard sharing, file transfer, 3D acceleration, and
microphone input. Do not add shared folders, USB redirection, a microphone,
bridged networking, or another network interface.

The VM definitions, libvirt metadata, and images are persisted across the
host's root rollback in `~/.config/libvirt`, `~/.local/share/libvirt`, and
`~/.local/share/images`. They are encrypted at rest by the host's existing LUKS
volume.

Whonix's KVM documentation is community-supported. Read the upstream
[KVM guide](https://www.whonix.org/wiki/KVM),
[limitations](https://www.whonix.org/wiki/Whonix_and_Tor_Limitations), and
[post-installation advice](https://www.whonix.org/wiki/Post_Install_Advice)
before relying on this setup.

## Enable the host

[The host module](../modules/nixos/whonix-kvm.nix) enables KVM tooling and
selects the user session. It does not import or upgrade guests. Only if the
module is newly enabled, activate the system from the repository in your own
terminal (requires elevation).

```sh
just switch
```

If group memberships changed, save work and log out and back in to acquire
`kvm` and `libvirtd`. Check KVM access and the user connection. The latter
may start the session daemon.

```sh
test -r /dev/kvm && test -w /dev/kvm
virsh -c qemu:///session list --all
```

Use `qemu:///session` throughout. The system libvirt connection shown by some
tools is not used for Whonix, and the host does not need a libvirt bridge or a
firewall exception.

## Download and verify

For a **fresh import only**, start `bash` from Fish. Stay in that Bash shell
through the import. Run one block at a time and stop on any failure. Create
a private staging directory and note its printed path.

```bash
stage=$(mktemp -d "$HOME/downloads/whonix-import.XXXXXXXX") && cd "$stage" && pwd
```

Save the current stable LXQt KVM archive from the
[official KVM download page](https://www.whonix.org/wiki/KVM#Download_Whonix)
and its matching verification files there. Follow the upstream
[image verification guide](https://www.whonix.org/wiki/Verify_the_images)
to authenticate the signing key and verify this exact archive with OpenPGP
or Signify. For Signify, verify the signature on the checksum file first,
then check the archive against that file. Stop if the expected archive is
missing from the successful checks or the key cannot be authenticated.

## Extract and import

Extract only the verified archive. GNU tar's `-S` preserves sparse files.
Read the binary license before deciding whether to proceed.

```bash
(
  set -eu
  shopt -s nullglob
  archive=(Whonix-LXQt-*.libvirt.xz)
  [[ ${#archive[@]} == 1 ]]
  tar -xSvf "${archive[0]}"
  more WHONIX_BINARY_LICENSE_AGREEMENT
)
```

Continue only if you accept the license. Inspect both supplied XML files
without editing them and check the existing user domains and storage pools.

```bash
touch WHONIX_BINARY_LICENSE_AGREEMENT_accepted
less Whonix-Gateway*.xml Whonix-Workstation*.xml
virsh -c qemu:///session list --all
virsh -c qemu:///session pool-list --all
```

Confirm the domain names are `Whonix-Gateway` and `Whonix-Workstation`, each
using its matching `.qcow2` volume in the `default` pool. Check the isolation
settings below. Stop if the templates differ, either guest already exists or
you find a previous import. Never repoint a pool used by other guests.

The [upstream image directory](https://www.whonix.org/wiki/KVM#Image_File_Installation)
is `~/.local/share/libvirt/images`. This host also persists the older
`~/.local/share/images`. Use the existing pool's target. If there is no
`default` pool, the block below creates one at the upstream path.

**This block changes persistent VM storage and definitions.** Run the whole
subshell together. It checks both guests and both locations before importing.
If a step fails, inspect the staged files, pool and domains before proceeding.
A partial import is possible. Do not delete existing images or rerun blindly.

```bash
(
  set -euo pipefail
  shopt -s nullglob
  session() { virsh -c qemu:///session "$@"; }
  [[ $PWD == "$stage" && -f WHONIX_BINARY_LICENSE_AGREEMENT_accepted ]]
  domains=$(session list --all --name)
  pools=$(session pool-list --all --name)
  images="$HOME/.local/share/libvirt/images"
  legacy="$HOME/.local/share/images"
  for guest in Whonix-Gateway Whonix-Workstation; do
    if grep -Fxq "$guest" <<< "$domains"; then echo "Already defined: $guest" >&2; exit 1; fi
    xml=("$guest"*.xml)
    disk=("$guest"*.qcow2)
    [[ ${#xml[@]} == 1 && ${#disk[@]} == 1 ]]
    for dir in "$images" "$legacy"; do
      [[ ! -e "$dir/$guest.qcow2" && ! -L "$dir/$guest.qcow2" ]]
    done
  done
  if grep -Fxq default <<< "$pools"; then
    target=$(session pool-dumpxml default --xpath '/pool[@type="dir"]/target/path/text()')
    [[ $target == "$images" || $target == "$legacy" ]]
    images=$target
    active=$(session pool-list --name)
    grep -Fxq default <<< "$active"
  else
    mkdir -p -m 700 "$images"
    session pool-define-as default dir --target "$images"
    session pool-start default
    session pool-autostart default
  fi
  for guest in Whonix-Gateway Whonix-Workstation; do
    mv -T --update=none-fail -- "$guest"*.qcow2 "$images/$guest.qcow2"
  done
  session pool-refresh default
  session define Whonix-Gateway*.xml
  session define Whonix-Workstation*.xml
)
```

An existing pool must be active. Inspect `virsh -c qemu:///session pool-dumpxml default`
before deciding whether to start an inactive pool. After a successful import,
exit Bash and inspect the effective configuration before first boot.

```sh
virsh -c qemu:///session dumpxml Whonix-Gateway | rg 'interface|backend|clipboard|filetransfer|filesystem|redirdev|codec'
virsh -c qemu:///session dumpxml Whonix-Workstation | rg 'interface|backend|clipboard|filetransfer|filesystem|redirdev|codec'
```

The Gateway must have one `type='user'` interface with a `type='passt'`
backend and one `type='udp'` interface. The Workstation must have only one
`type='udp'` interface. Both displays must show clipboard and file transfer as
disabled; neither VM should contain a filesystem, USB redirection device, or
microphone codec.

## Operate Whonix

Start the Gateway first, followed by the Workstation:

```sh
virsh -c qemu:///session start Whonix-Gateway
virsh -c qemu:///session start Whonix-Workstation
virt-manager -c qemu:///session
```

On first boot, complete Whonix's setup. To update either guest, reboot it and
select `PERSISTENT Mode | SYSMAINT Session | system maintenance tasks` in its
boot menu, then choose **Install Updates** in the System Maintenance Panel.
Keep the Gateway running while updating the Workstation. After updates finish,
reboot into `PERSISTENT Mode | USER Session | daily activities`.

Run `systemcheck` in the Workstation and confirm that its browser reports a Tor
exit address. Only applications in the Workstation use the Gateway. The host
browser still uses the host network.

Shut down the Workstation before the Gateway:

```sh
virsh -c qemu:///session shutdown Whonix-Workstation
virsh -c qemu:///session domstate Whonix-Workstation
```

Shutdown is asynchronous. Repeat the state check until it reports `shut off`
before requesting Gateway shutdown.

```sh
virsh -c qemu:///session shutdown Whonix-Gateway
```

The VMs are deliberately not configured to autostart. Before a host reboot or
shutdown, confirm both have stopped with:

```sh
virsh -c qemu:///session list
```

For upgrades, follow the current upstream guidance. Apply normal package
updates inside each guest. When Whonix recommends replacing the images, export
only necessary data through an explicit, temporary mechanism, shut down both
VMs, and follow the upstream cleanup and import procedure. Do not overwrite the
existing qcow2 files in place.

Whonix does not protect against a compromised NixOS host: the host controls the
hypervisor and can observe VM activity. Qubes-Whonix is the stronger choice if
host compromise is part of the threat model.
