# NixOS Configurations

This repository contains the [NixOS](https://nixos.wiki/wiki/NixOS) and
[Home Manager](https://nixos.wiki/wiki/Home_Manager) configurations for all of
my systems. Requires [Nix Flakes](https://nixos.wiki/wiki/Flakes).

## Hosts

- `nix`: Proxmox LXC intended for the host `example-host`.
  - Hostname: `example-host`
  - LAN name: `example.org`
  - Static IP: `192.0.2.10/24`
  - Gateway: `192.0.2.1`
  - SSH target: `ssh drew@example.org`

Build the Proxmox LXC template with:

```sh
nix build .#example-host-lxc-template
```

Upload the resulting tarball to Proxmox as `local:vztmpl/nixos-lxc-example-host.tar.xz`,
then let the OpenTofu configuration create and start the container.

This host is SSH-only. It does not declare any HTTP service for the homelab
reverse proxy.
