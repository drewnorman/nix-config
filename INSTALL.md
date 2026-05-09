# Installation

## Proxmox Lab Nix Host (`example-host`)

The `example-host` flake output targets the Proxmox LXC of the same name.
The OpenTofu configuration reserves `192.0.2.10`, keeps the container
running, and local DNS resolves `example.org` to that address.

### 1. Build the LXC template

```sh
nix build .#example-host-lxc-template
```

### 2. Upload to Proxmox

Upload `result` to the Proxmox host as:

```
local:vztmpl/nixos-lxc-example-host.tar.xz
```

### 3. Provision with OpenTofu

Apply the OpenTofu configuration. It will create and start the
container from the uploaded template.

### 4. Connect

```sh
ssh drew@example.org
```

### Rebuilding

Once the container is running, rebuild in place from this repo:

```sh
nixos-rebuild switch --flake .#example-host --target-host drew@example.org --use-remote-sudo
```
