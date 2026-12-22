"""Synthetic Home Manager generations and Firefox directories only."""

import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


with TemporaryDirectory() as tmp:
    home = Path(tmp)
    store = home / "store"
    root = home / ".mozilla/firefox"
    personal, work = root / "Synthetic Personal", root / "Synthetic Work"
    first, second = home / "first", home / "second"
    first.write_text(personal.name + "\n")
    second.write_text(work.name)
    old, new = [store / (letter * 32 + "-home-manager-files") for letter in "ab"]
    for files in (old, new):
        preferences = files / ".config/firefox-preferences"
        preferences.mkdir(parents=True)
        for role in ("personal", "work"):
            (preferences / (role + ".js")).write_text(role)
    generation = home / "home-files"
    generation.symlink_to(new)

    def activate(mode="link", ok=True):
        result = subprocess.run(
            [sys.executable, "-I", sys.argv[1], mode, generation, first, second],
            env={**os.environ, "HOME": tmp}, capture_output=True, text=True,
        )
        assert (result.returncode == 0) == ok, result.stderr
        assert "Synthetic" not in result.stderr + result.stdout

    activate()
    assert not root.exists()
    personal.mkdir(parents=True)
    prefs = personal / "user.js"
    legacy = old / prefs.relative_to(home)
    legacy.parent.mkdir(parents=True)
    legacy.write_text("legacy")
    prefs.symlink_to(legacy)
    activate("check")
    assert prefs.readlink() == legacy
    # Home Manager retires the old link between preflight and linking.
    prefs.unlink()
    activate()
    assert prefs.readlink() == preferences / "personal.js" and not work.exists()
    work.mkdir()
    other = work / "user.js"
    prefs.unlink()
    prefs.symlink_to(old / ".config/firefox-preferences/personal.js")
    other.write_text("preserve me")
    for mode in ("check", "link"):
        activate(mode, ok=False)
        assert other.read_text() == "preserve me" and prefs.readlink().is_relative_to(old)
    other.unlink()
    other.symlink_to(home / "unrelated")
    activate(ok=False)
    assert other.readlink() == home / "unrelated"
    other.unlink()

    for invalid in ("", ".", "..", "../Synthetic", "/Synthetic", "Synthetic\nInjected", personal.name):
        second.write_text(invalid)
        activate(ok=False)
        assert prefs.readlink().is_relative_to(old) and not other.is_symlink()
    second.write_text(work.name)
    work.rmdir()
    work.symlink_to(personal)
    activate(ok=False)
    work.unlink()
    work.mkdir()

    activate()
    activate()
    assert prefs.readlink() == preferences / "personal.js" and prefs.read_text() == "personal"
    assert other.readlink() == preferences / "work.js" and other.read_text() == "work"

    # Rolling back between private generations restores both older links.
    generation.unlink()
    generation.symlink_to(old)
    activate()
    assert all(path.readlink().is_relative_to(old) for path in (prefs, other))
    root.rename(home / "Synthetic outside")
    root.symlink_to(home / "Synthetic outside")
    activate(ok=False)
