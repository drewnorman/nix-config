# NixOS Configurations

This repository contains the [NixOS](https://nixos.wiki/wiki/NixOS) and
[Home Manager](https://nixos.wiki/wiki/Home_Manager) configurations for all of
my systems. Requires [Nix Flakes](https://nixos.wiki/wiki/Flakes).

## Hosts

- `nix`: Proxmox VM intended for the host `example-host`.
  - Hostname: `example-host`
  - LAN name: `example.org`
  - Static IP: `192.0.2.10/24`
  - Gateway: `192.0.2.1`
  - SSH target: `ssh drew@example.org`

Build or switch the Proxmox Nix host with:

```sh
sudo nixos-rebuild switch --flake .#nix
```

This host is SSH-only for now. It does not declare any HTTP service for the
reverse proxy.
