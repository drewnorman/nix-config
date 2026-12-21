"""Small offline regressions for service expectations and reboot guidance."""

import runpy
from pathlib import Path
from tempfile import TemporaryDirectory

doctor = runpy.run_path("scripts/workstation-doctor.py")
report = doctor["service_report"]
units = {
    "podman.socket": "active",
    "podman.service": "inactive",
    "traefik-routes.service": "active",
    "traefik-local-proxy.service": "active",
    "traefik-local-proxy-start.service": "inactive",
    "drew-ags-keep-awake.service": "inactive",
}
assert report(units, True) == "failed none · unexpectedly down none"
units.pop("traefik-routes.service")
units.update({"podman.socket": "inactive", "sway-session.target": "active", "mako.service": "failed"})
summary = report(units, True)
assert "podman.socket (inactive)" in summary
assert "traefik-routes.service (not loaded)" in summary
assert "failed mako.service" in summary
assert "ags.service (not loaded)" in summary

scrub = "btrfs-scrub@-.timer"
assert scrub not in report({}, False, ["fstrim.timer"])
assert f"{scrub} (not loaded)" in report({}, False, [scrub])
assert scrub not in report({scrub: "active"}, False, [scrub])

with TemporaryDirectory() as temp:
    booted, active = (Path(temp) / name for name in ("booted", "active"))
    booted.mkdir()
    active.mkdir()
    for file in ("kernel", "initrd"):
        (booted / file).touch()
        (active / file).symlink_to(booted / file)
    changes = doctor["boot_changes"]
    assert "reboot" not in changes(booted, active)
    for file in ("initrd", "kernel"):
        (active / file).unlink()
        (active / file).touch()
        assert ("reboot" in changes(booted, active)) == (file == "kernel")
