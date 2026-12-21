"""Run only with disposable projects, history and tmux state."""

import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
from unittest.mock import patch

launcher = runpy.run_path(sys.argv[1])
sandbox = tempfile.TemporaryDirectory()
path = os.environ["PATH"]
os.environ.clear()
os.environ.update(HOME=sandbox.name, PATH=path, XDG_RUNTIME_DIR=sandbox.name, LANG="C.UTF-8")
os.chdir(sandbox.name)
code = Path.home() / "code"
personal = code / "personal"
work = code / "work"
first = personal / "site"
second = work / "ACME" / "site"
odd = work / "ACME" / "nested" / "-weird : ' $(touch BAD) ; #{} #S 🐟"
for repo in (first, second, odd, first / "nested", personal / ".hidden"):
    subprocess.run(["git", "init", "-q", repo], check=True)
    (repo / ".envrc").write_text("touch UNTRUSTED\n")
linked = personal / "linked\nworktree"
linked.mkdir()
(linked / ".git").touch()
(personal / "alias").symlink_to(first)
(personal / "plain").mkdir()
subprocess.run(["zoxide", "add", second, personal / "plain"], check=True)
name = launcher["session_name"]
assert name(first) != name(second)
assert name(first) == name(Path(str(first)))
assert set(launcher["repositories"](code)) == {first, second, odd, linked}
assert launcher["ranked"](code, {}, None)[0] == second
sessions = {name(first): 8, name(odd): 3}
projects = launcher["ranked"](code, sessions, name(odd))
assert projects == [odd, first, second, linked]
for status, output, expected in [
    (130, "", None), (1, "", None), (0, "\n2\n", (second, "")),
    (0, "ctrl-e\n0\n", (odd, "ctrl-e")), (0, "ctrl-s\n3\n", (linked, "ctrl-s")),
]:
    with patch("subprocess.run", return_value=subprocess.CompletedProcess([], status, output)) as fzf:
        assert launcher["choose"](code, projects, sessions, name(odd)) == expected
        rows = fzf.call_args.kwargs["input"].splitlines()
        assert len(rows) == 4 and "focused" in rows[0] and "session" in rows[1]
assert not list(code.rglob("UNTRUSTED"))
