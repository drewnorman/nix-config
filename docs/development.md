# Development environments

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
default shell only in this Nix repository because it installs its commit hook.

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
