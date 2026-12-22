"""Prepare private development files from the trusted, pre-migration checkout."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess


def settings(git, ssh, noreply):
    # Parse only the old modules' simple literals. Never evaluate the revision.
    names = re.findall(r'^\s*name = "([^"\n]+)";', git, re.M)
    emails = re.findall(r'^\s*email = "([^"\n]+)";', git, re.M)
    work, = re.findall(r'condition = "gitdir:~/code/([\w-]+)/";', git)
    exceptions, = re.findall(r'header = "Host \* ((?:![\w*.-]+ ?)+)";', ssh)
    if (len(names) != 2 or len(emails) != 2 or work == "personal"
            or not re.fullmatch(r"[\w+-]+@users\.noreply\.github\.com", noreply)):
        raise ValueError
    files = {
        "project-roots": f"personal\n{work}\n",
        "ssh": f"Host * !github.com !ssh.bitbucket.org {exceptions}\n  IdentityFile ~/.ssh/%r@%h\n",
        "gitconfig": (
            '[includeIf "gitdir:~/code/personal/"]\n  path = personal.gitconfig\n'
            f'[includeIf "gitdir:~/code/{work}/"]\n  path = work.gitconfig\n'
        ),
    }
    for role, name, email in zip(("personal", "work"), names, (noreply, emails[1])):
        files[role + ".gitconfig"] = (
            f"[user]\n  name = {json.dumps(name, ensure_ascii=False)}\n"
            f"  email = {json.dumps(email, ensure_ascii=False)}\n"
        )
    return files


def prepare(target, files):
    # Never replace a previous setup or follow a destination symlink.
    target.mkdir(mode=0o700)
    for name, content in files.items():
        with (target / name).open("x", encoding="utf-8") as output:
            output.write(content)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision", help="local revision before private settings were introduced")
    parser.add_argument("noreply", help="GitHub-provided public commit email")
    args = parser.parse_args()
    os.umask(0o077)
    try:
        commit = subprocess.check_output(
            ["git", "rev-parse", "--verify", "--end-of-options", args.revision + "^{commit}"],
            text=True, stderr=subprocess.DEVNULL,
        ).strip()

        def module(name):
            return subprocess.check_output(
                ["git", "show", f"{commit}:home/drew/modules/{name}.nix"],
                text=True, stderr=subprocess.DEVNULL,
            )

        files = settings(module("git"), module("ssh"), args.noreply)
        persist = Path("/persist")
        parent = persist / Path.home().relative_to("/") / ".config"
        if (os.geteuid() == 0 or not persist.is_mount() or parent.resolve() != parent
                or parent.stat().st_uid != os.geteuid()):
            raise ValueError
        prepare(parent / "workstation", files)
    except FileExistsError:
        parser.error("Private configuration already exists. Review it locally before proceeding.")
    except (OSError, ValueError, subprocess.CalledProcessError):
        parser.error("Check the revision, public email and persistent home. Inspect any partial output.")


if __name__ == "__main__":
    main()
