set dotenv-load := false

install-hooks:
    git config core.hooksPath .githooks

switch:
    nh os switch .

build:
    nh os build .

boot:
    nh os boot .

check-desktop:
    nix run .#check-desktop

check:
    nix flake check

fmt:
    nix fmt

check-fmt:
    nix build --no-link -L .#checks.x86_64-linux.formatting

lint:
    nix build --no-link -L .#checks.x86_64-linux.lint

test-build:
    nix build .#nixosConfigurations.x1c-g9.config.system.build.toplevel --no-link

# Update selected root inputs (default nixpkgs), check and compare without switching.
[positional-arguments]
update-system *inputs:
    ./scripts/update-system.sh "$@"

update-codex-desktop: (update-system "codex-desktop-linux")

baseline seconds="30":
    ./scripts/workstation-baseline.sh {{quote(seconds)}}

# Compare the checkout's declarations with live mounts and application paths.
persistence-audit:
    python3 -B scripts/persistence-audit.py

# Inspect the running workstation without starting services or containers.
doctor:
    python3 -B scripts/workstation-doctor.py

# Check both the index and tracked working files before building a flake.
check-privacy:
    nix shell -f scripts/privacy-tools.nix -c python3 -I scripts/check-privacy.py

# Check the committed publication candidate against a local upstream reference.
check-publish base="origin/master":
    nix shell -f scripts/privacy-tools.nix -c python3 -I scripts/check-privacy.py --publish {{quote(base)}}
