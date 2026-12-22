"""Link public preferences into existing Firefox profiles without logging their names."""

from contextlib import ExitStack
import os
from pathlib import Path
import re
import secrets
import sys


def basename(secret):
    name = Path(secret).read_text(encoding="utf-8").removesuffix("\n")
    if not name.isprintable() or not name.strip() or name.startswith(".") or "/" in name:
        sys.exit("Invalid Firefox directory basename in the workstation secrets.")
    return name


def current_link(fd, store, relative, name):
    try:
        target = Path(os.readlink("user.js", dir_fd=fd))
    except FileNotFoundError:
        return None
    except OSError:
        sys.exit("Refusing to replace an unmanaged Firefox user.js file.")
    # Accept only this role's earlier link or the original Home Manager destination.
    generation = target.relative_to(store).parts[0] if target.is_relative_to(store) and target != store else ""
    root = store / generation
    if not re.fullmatch(r"[a-z0-9]{32}-home-manager-files", generation) or target not in (
        root / relative, root / ".mozilla/firefox" / name / "user.js"
    ):
        sys.exit("Refusing to replace an unrelated Firefox user.js link.")
    return target


def install(fd, source, previous):
    if previous is None:
        # symlink fails if a file appeared after the check.
        os.symlink(source, "user.js", dir_fd=fd)
    elif previous != source:
        tmp = ".user.js-" + secrets.token_hex(8)
        os.symlink(source, tmp, dir_fd=fd)
        try:
            if os.readlink("user.js", dir_fd=fd) != str(previous):
                sys.exit("Firefox user.js changed during activation. Retry activation.")
            os.replace(tmp, "user.js", src_dir_fd=fd, dst_dir_fd=fd)
        finally:
            try:
                os.unlink(tmp, dir_fd=fd)
            except FileNotFoundError:
                pass


def main(mode, generation, personal, work):
    files = Path(generation).resolve(strict=True)
    names = (basename(personal), basename(work))
    if names[0] == names[1]:
        sys.exit("Firefox profiles must have distinct directories.")

    with ExitStack() as stack:
        def directory(name, parent=None):
            fd = os.open(name, os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent)
            stack.callback(os.close, fd)
            return fd

        try:
            root = directory("firefox", directory(Path.home() / ".mozilla"))
        except FileNotFoundError:
            return
        pending = []
        for role, name in zip(("personal", "work"), names):
            try:
                fd = directory(name, root)
            except FileNotFoundError:
                continue
            if pending and os.path.sameopenfile(fd, pending[0][0]):
                sys.exit("Firefox profiles must have distinct directories.")
            relative = Path(".config/firefox-preferences") / (role + ".js")
            source = files / relative
            if not source.is_file():
                sys.exit("Missing Home Manager Firefox preferences.")
            pending.append((fd, source, current_link(fd, files.parent, relative, name)))

        if mode == "link":
            for args in pending:
                install(*args)


if __name__ == "__main__":
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError):
        sys.exit("Cannot prepare Firefox preferences. Check workstation secrets and profile directories.")
