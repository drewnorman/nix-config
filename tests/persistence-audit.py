"""Offline fixture for bind mounts, optional files and shallow app discovery."""

import runpy
from pathlib import Path
from tempfile import TemporaryDirectory

audit = runpy.run_path("scripts/persistence-audit.py")["audit"]
with TemporaryDirectory() as temp:
    root = Path(temp)
    home = root / "home"
    persist = root / "persist"
    data = persist / home.relative_to("/")
    app = home / ".config/An App"
    optional = home / ".optional"
    config = {
        "homeDirectory": str(home),
        "systemPersistence": {"directories": ["/var/lib/example"], "files": []},
        "homePersistence": {"directories": [".config/An App", ".local/share/other"], "files": [".optional"]},
        "managed": [".config/generated/settings/theme"],
    }
    mounted = {persist: ("0:32", Path("/persist"))}
    for path in (app, home / ".local/share/other", Path("/var/lib/example")):
        mounted[path] = ("0:32", Path("/persist") / path.relative_to("/"))
    for path in (
        app,
        home / ".config/generated/settings",
        data / ".config/OpenSCAD",
        data / ".local/share/whisper",
        data / ".config/An App/private",
    ):
        path.mkdir(parents=True)
    optional.symlink_to(data / ".optional")
    (home / ".config/generated/runtime").touch()
    (home / ".config/unknown").mkdir()
    (home / ".config/unknown/state").touch()
    (home / ".config/shortcut").symlink_to(app)
    (persist / "secrets").mkdir()

    missing, limited, ephemeral, historical = audit(config, mounted, persist)
    assert not missing and not limited
    assert ephemeral == {home / ".config/unknown", home / ".config/generated"}
    assert historical == {data / ".config/OpenSCAD", data / ".local/share/whisper"}

    optional.unlink()
    del mounted[app]
    mounted[Path("/var/lib/example")] = ("0:32", Path("/persist/var/lib/wrong"))
    assert audit(config, mounted, persist)[0] == {optional, app, Path("/var/lib/example")}
    assert audit(config, {}, persist)[0] == {persist}
