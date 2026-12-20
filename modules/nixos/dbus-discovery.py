"""Prune redundant Nix store lookups without rewriting D-Bus policy XML."""

import re
import sys
from pathlib import Path

source, profile, out = map(Path, sys.argv[1:])


def services(directory):
    return {path.resolve(strict=True) for path in directory.glob("*.service")}


def prune(bus):
    xml = (source / f"{bus}.conf").read_text()
    seen = set()
    # On NixOS the session bus already scans the system profile via
    # XDG_DATA_DIRS. The system bus needs its explicit store directory.
    if bus == "session" and "<standard_session_servicedirs/>" in xml:
        seen.update(services(profile / "share/dbus-1/services"))

    def keep(match):
        files = services(Path(match[1]))
        if files and files <= seen:
            return ""
        seen.update(files)
        return match[0]

    return re.sub(r"<servicedir>(/nix/store/[^<]+)</servicedir>", keep, xml)


for scope in ("system", "session"):
    (out / f"{scope}.conf").write_text(prune(scope))
