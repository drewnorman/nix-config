# Development environments

Before the first switch, [prepare the private Git, SSH and project settings](private-development.md).

## Project sessions

**Alt+P** opens the project picker. **Enter** focuses, reattaches or creates
a project terminal. **Ctrl+S** opens a Fish shell in the project, adding a
window if its session exists. **Ctrl+E** opens `nvim .` in another window,
loading the trusted direnv environment before the first prompt. **Esc**
cancels. Discovery never grants trust to an `.envrc`.

If a project is missing, check for a `.git` file or directory within three
levels under one of the directories named in
`~/.config/workstation/project-roots`. List one immediate child of `~/code` per
line. If the file is absent, only `personal` is searched. The
[launcher](../home/drew/scripts/project-launcher.py) skips hidden directories
and symlinks, avoids descending into `vendor` and `node_modules`, and stops at
the first repository on each path. It ranks the focused project, existing
sessions and Zoxide history first. Use the relative path to tell duplicate
names apart.

Ordinary interactive Fish terminals attach to the `default` tmux session.
Project sessions are keyed by path. Reuse requires `@drew_project=1` and
a matching `session_path`. Leave manually created sessions unmarked.
The [tmux prefix](../home/drew/config/tmux/tmux.conf) is **Ctrl+Space**.
Follow it with **d** to detach, **c** for a window or **=** / **-** to
split the pane. Detaching leaves its processes running.

## Project shells

From a project directory inside tmux, start a Fish session with the tools
from this checkout. Exit the child shell to return to the original environment.

```fish
nix develop "$HOME/code/personal/nix-config#wordpress" --command fish
```

Replace `wordpress` with any of the names below. To run a single command,
replace `fish` with the command and its arguments.

| Shell | Tools |
| --- | --- |
| `wordpress` | PHP, Composer, PHP CS Fixer, WP-CLI |
| `frontend` | Node.js, npm, Yarn, TypeScript, Prettier, Playwright with packaged browsers |
| `haskell` | GHC, Cabal, Haskell Language Server, HLint, Fourmolu |
| `electronics` | ngspice and Icarus Verilog |
| `native` | C/C++ compiler, Make, CMake, Ninja, pkg-config, GDB |

In the WordPress shell, `wp` runs on PHP 8.4 to keep WP-CLI 2.12.0's JSON
output clean. The standalone `php` command still uses the default PHP 8.5.

The named shells leave Git hooks and project dependencies alone. Use the
default shell (`nix develop`) only in this Nix repository. Its
[shell hook](../shell.nix) changes the current repository's `core.hooksPath`
to `.githooks`. Entering a shell can evaluate, download or build dependencies.

For a project where you want automatic loading, the following Bash snippet
goes in its `.envrc`. Review the file before running `direnv allow`. The
existing Fish integration unloads the environment when you leave the project.

```bash
local_workstation="$HOME/code/personal/nix-config"
watch_file "$local_workstation/development-shells.nix"
use flake "$local_workstation#frontend"
```

## Neovim recovery

The wrapped editor normally reads `home/drew/nvim/init.lua` from the checkout
above. If the file is unavailable, it uses the configuration bundled with the
active generation. To bypass a broken but readable checkout for one session,
run this in Fish.

```fish
env DREW_NVIM_RECOVERY=1 nvim
```

Recovery uses the same installed plugins, disables automatic installation
and keeps a writable copy of the bundled lockfile under Neovim's state
directory. Without a cached Lazy installation, core settings and the packaged
Tree-sitter support still load offline. The `,ev` mapping opens the active
configuration, which is read-only in recovery. Edit the checkout directly
to repair it, then relaunch normally.

## Rootless Podman and Traefik

The launcher handles navigation. Use each project's README and Just recipes
for setup, startup and teardown. Check the Compose file, project name,
profiles and any database setup first. Stopping normally keeps the container
for reuse. Removing it loses its writable layer. Removing volumes or replacing
a database can destroy persistent data. Rootless storage under
`~/.local/share/containers` survives a root rollback. Booting an older system
generation will not recover deleted data.

### How a route appears

[Home Manager](../home/drew/modules/containers.nix) supplies the `local-proxy`
network and Traefik Quadlet. The user manager starts the proxy via
`default.target`. A second startup path runs after 15 seconds, reloads user
units and requests the same service. Traefik listens on `127.0.0.1:80`.

The host [route publisher](../home/drew/scripts/traefik-routes.py) uses the
Podman CLI, watches events and reconciles every minute. It writes
`$XDG_RUNTIME_DIR/traefik-routes/routes.yaml` only when routes exist.
Traefik watches the directory mounted read-only at `/routes`. The Podman
API socket stays on the host at `$XDG_RUNTIME_DIR/podman/podman.sock`.
Never mount a management socket in the proxy.

Example Compose fragment for an HTTP backend listening on container port
8080. Keep any private project networks needed by the application.

```yaml
services:
  web:
    networks: [local-proxy]
    labels:
      traefik.enable: "true"
      traefik.docker.network: local-proxy
      traefik.http.routers.example.rule: "Host(`example.localhost`)"
      traefik.http.routers.example.entrypoints: web
      traefik.http.services.example.loadbalancer.server.port: "8080"
networks:
  local-proxy:
    external: true
```

The backend needs a running container, a `local-proxy` IPv4 address and
either a healthy check or no health check. Use unique router and service
names across running projects. The service name defaults to the router name.
Set `traefik.http.routers.example.service` if they differ. For aliases, join
`Host(...)` clauses with `||` in one rule. Only the `web` entry point is
supported. Duplicate router or service names suppress conflicting routes.
Unsupported Traefik labels, including middleware and TLS, exclude the entire
container.

### Diagnose a missing route

These read-only checks show service state, the published port and the
proxy's mounts without printing project environments. Run them as the
regular user.

```fish
systemctl --user is-active podman.socket traefik-routes.service traefik-local-proxy.service
podman port traefik-local-proxy 80
podman inspect --format '{{range .Mounts}}{{.Destination}} writable={{.RW}}{{end}}' traefik-local-proxy
```

Expect three active units, `127.0.0.1:80` and `/routes writable=false`.
An inactive `podman.service` is normal when its socket is listening.
An empty route directory and an unmatched HTTP 404 are normal with no
eligible projects.

- **Connection refused** — check the proxy service and port binding.
- **Unexpected 404** — check the requested hostname, network membership,
  health and labels. Look for rejected labels or conflicts in
  `journalctl --user -u traefik-routes.service -b -n 30 --no-pager`.
- **Gateway error** — check the backend is listening on its container
  network interface at the declared internal port.

Review logs locally for private data before sharing. Restarting the proxy
interrupts all routed projects.
