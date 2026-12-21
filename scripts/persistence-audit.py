#!/usr/bin/env python3
"""Compare checkout declarations with live mounts and shallow application metadata."""

import argparse
import json
import subprocess
import sys
from pathlib import Path


def declarations():
    # Reuse the baseline's lazy projection without evaluating its package or file hashes.
    baseline = Path("tests/workstation-baseline.nix").read_text()
    expression = f"""
      config: let home = config.home-manager.users.drew.home; in {{
        inherit (({baseline}) config) systemPersistence homePersistence;
        inherit (home) homeDirectory;
        managed = map (item: item.target) (builtins.attrValues home.file);
      }}
    """
    return json.loads(
        subprocess.check_output(
            [
                "nix",
                "eval",
                "--no-update-lock-file",
                "--json",
                ".#nixosConfigurations.x1c-g9.config",
                "--apply",
                expression,
            ]
        )
    )


def mounts():
    data = subprocess.check_output(
        [
            "findmnt",
            "--json",
            "--list",
            "--types",
            "btrfs",
            "--output",
            "TARGET,FSROOT,MAJ:MIN",
        ]
    )
    return {Path(m["target"]): (m["maj:min"], Path(m["fsroot"])) for m in json.loads(data)["filesystems"]}


def audit(config, mounted, persist=Path("/persist")):
    home = Path(config["homeDirectory"])
    directories, files = set(), set()
    for root, store in [(Path("/"), config["systemPersistence"]), (home, config["homePersistence"])]:
        directories.update(root / name for name in store["directories"])
        files.update(root / name for name in store["files"])
    declared = directories | files
    missing, limited, ephemeral, historical = set(), set(), set(), set()
    device, fsroot = mounted.get(persist, (None, None))
    if fsroot != Path("/persist"):
        return {persist}, limited, ephemeral, historical

    for path in declared:
        source = persist / path.relative_to("/")
        if mounted.get(path) == (device, fsroot / path.relative_to("/")):
            continue
        try:
            # Impermanence "auto" links optional files until first use, even if dangling.
            if path in files and path.is_symlink() and path.readlink() == source:
                continue
            missing.add(path)
        except OSError:
            limited.add(path)

    def children(path):
        try:
            if not path.is_symlink():
                return list(path.iterdir())
        except FileNotFoundError:
            pass
        except OSError:
            limited.add(path)
        return []

    # Only visit structural parents, never inventory a persisted application's contents.
    parents = {parent for path in declared for parent in path.parents}
    # Direct SOPS, login and host-key storage lives outside impermanence declarations.
    direct = {Path("/secrets"), Path("/etc/ssh"), Path("/etc/sops")}

    def inspect_store(parent):
        for entry in children(parent):
            target = Path("/") / entry.relative_to(persist)
            if target in declared or target in direct:
                continue
            if target in parents and not entry.is_symlink():
                inspect_store(entry)
            else:
                historical.add(entry)

    inspect_store(persist)

    # A mutable entry merits review, not automatic persistence. Ignore generated
    # Home Manager trees, symlinks, empty directories and disposable caches.
    managed = {home / name for name in config["managed"]}
    managed_parents = {parent for path in managed for parent in path.parents}
    for root in [home, home / ".config", home / ".local/share"]:
        if root in directories:
            continue
        for app in children(root):
            if root == home and (not app.name.startswith(".") or app.name in {".local", ".cache", ".config"}):
                continue
            if app in declared or app in managed or app.is_symlink():
                continue
            if app.is_file() or (
                app.is_dir()
                and any(
                    child not in managed_parents and child not in declared and not child.is_symlink()
                    for child in children(app)
                )
            ):
                ephemeral.add(app)
    return missing, limited, ephemeral, historical


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--summary", action="store_true", help="only list problems and counts")
    args = parser.parse_args()
    try:
        missing, limited, ephemeral, historical = audit(declarations(), mounts())
    except subprocess.CalledProcessError as error:
        print(f"Persistence audit unavailable: {error.cmd[0]} exited {error.returncode}", file=sys.stderr)
        return 2
    except (OSError, ValueError) as error:
        print(f"Persistence audit unavailable: {error}", file=sys.stderr)
        return 2

    print(
        f"{len(missing)} missing or incorrect mounts/links, "
        f"{len(limited)} inaccessible, {len(ephemeral)} unpersisted candidates, "
        f"{len(historical)} undeclared entries"
    )
    for label, paths in [
        ("WARN missing or incorrect mount/link", missing),
        ("UNKNOWN cannot inspect", limited),
        ("REVIEW possibly ephemeral application state", ephemeral),
        ("INFO outside declarations (possibly historical)", historical),
    ]:
        if paths and (not args.summary or paths is missing or paths is limited):
            print(label)
            for path in sorted(paths):
                print(" ", json.dumps(str(path)))
    return 2 if limited else int(bool(missing))


if __name__ == "__main__":
    sys.exit(main())
