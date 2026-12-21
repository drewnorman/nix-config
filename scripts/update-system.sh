#!/usr/bin/env bash
set -euo pipefail

# Serialize both update recipes across the lockfile replacement.
exec 9<flake.nix
flock -n 9 || {
  echo "Another update is running." >&2; exit 1
}

if ! git ls-files --error-unmatch -- flake.lock >/dev/null ||
  ! git diff --quiet -- flake.lock || ! git diff --cached --quiet -- flake.lock; then
  echo "A clean, tracked flake.lock is required. Check both staged and unstaged changes." >&2
  exit 1
fi
if (($# == 0)); then set -- nixpkgs; fi
for input in "$@"; do
  if [[ $input == -* ]] || ! jq -e --arg name "$input" '.nodes[.root].inputs | has($name)' flake.lock >/dev/null; then
    echo "Unknown root flake input: $input" >&2
    exit 2
  fi
done

scratch=$(mktemp -d)
cp flake.lock "$scratch/flake.lock"
cleanup() {
  local status=$?
  trap '' INT TERM HUP
  if ((status != 0)); then
    if ! cp "$scratch/flake.lock" flake.lock; then
      echo "Restore failed. Original lockfile retained at $scratch/flake.lock" >&2
      exit 1
    fi
    echo "Restored the original flake.lock." >&2
  fi
  rm -rf "$scratch"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

nix flake update "$@"
host=.#nixosConfigurations.x1c-g9
nix eval --no-update-lock-file --json "$host.config" --apply 'config: {
  firefox = config.programs.firefox.package.version;
  chromium = config.home-manager.users.drew.programs.chromium.package.version;
  kernel = config.boot.kernelPackages.kernel.version;
}' | jq .

# Some Nix versions report zero checks. Build all declared host checks directly.
nix flake check --no-update-lock-file --no-build
nix eval --no-update-lock-file --json .#checks.x86_64-linux --apply builtins.attrNames |
  jq -er '.[] | ".#checks.x86_64-linux.\(.)"' >"$scratch/checks"
mapfile -t checks <"$scratch/checks"
nix build --no-update-lock-file --no-link "${checks[@]}"
nix build --no-update-lock-file --out-link "$scratch/system" "$host.config.system.build.toplevel"
nix run --no-update-lock-file "$host.pkgs.nvd" -- diff /run/current-system "$scratch/system"
echo "Review the proposed changes with git diff -- flake.lock"
