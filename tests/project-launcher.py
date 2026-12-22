"""Run only with disposable projects, history and tmux state."""

import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import time
from unittest.mock import patch

launcher = runpy.run_path(sys.argv[1])
session_init = Path(sys.argv[2]).resolve()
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
discover = launcher["repositories"]
assert set(discover(code)) == {first, linked}
roots = Path.home() / ".config/workstation/project-roots"
roots.parent.mkdir(parents=True)
(code / "alias").symlink_to(work)
for invalid in ("..", "../work", "/tmp", "work/subfolder", ".hidden", "work\t"):
    roots.write_text(invalid)
    try:
        list(discover(code))
    except RuntimeError:
        pass
    else:
        raise AssertionError("Unsafe root accepted")
roots.write_text("personal\nwork\nwork\nalias\n")
assert len(list(discover(code))) == 4
assert set(discover(code)) == {first, second, odd, linked}
assert launcher["ranked"](code, {}, None)[0] == second
sessions = {name(first): ("$2", 8), name(odd): ("$3", 3)}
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

home = Path.home()
os.environ.update(TMUX_TMPDIR=str(home), TERM="xterm-256color", SHELL=shutil.which("fish"))
fish = home / ".config/fish"
fish.mkdir(parents=True)
(fish / "config.fish").write_text(session_init.read_text() + "\ndirenv hook fish | source\n")
editor = home / "nvim"
editor.write_text(f"""#!{shutil.which('bash')}
pwd > "$HOME/editor-path"
if [[ $TEST_DIRENV == loaded ]]; then touch "$HOME/loaded"; fi
""")
editor.chmod(0o700)
os.environ["PATH"] = str(home) + os.pathsep + path
tmux = launcher["tmux"]
open_session = launcher["open_session"]
managed = launcher["managed_sessions"]
assert not managed()
tmux("new-session", "-d", "-s", "default")
try:
    tmux("new-session", "-d", "-s", name(first), cwd=first)
    assert not managed()
    try:
        open_session(first, "ctrl-s")
    except subprocess.CalledProcessError:
        pass
    else:
        raise AssertionError("Adopted a manual session")

    sid = open_session(odd, "")
    assert managed()[name(odd)][0] == sid
    assert open_session(odd, "") == sid
    assert open_session(second, "ctrl-s") != sid
    assert open_session(linked, "") != sid
    assert tmux("display-message", "-p", "-t", sid + ":", "#{session_windows}") == b"1"
    open_session(odd, "ctrl-s")
    assert tmux("list-panes", "-s", "-t", sid, "-F", "#{pane_current_path}") == (
        os.fsencode(odd) + b"\n" + os.fsencode(odd)
    )
    open_session(odd, "ctrl-e")
    for _ in range(100):
        if (home / "editor-path").exists() and (home / "editor-path").stat().st_size:
            break
        time.sleep(0.03)
    assert (home / "editor-path").read_bytes() == os.fsencode(odd) + b"\n"
    # Only the disposable fixture below is trusted. Test the editor's
    # pre-prompt environment independently of the original shell.
    (second / ".envrc").write_text("export TEST_DIRENV=loaded\n")
    subprocess.run(["direnv", "allow"], cwd=second, check=True)
    open_session(second, "ctrl-e")
    for _ in range(100):
        if (home / "loaded").exists():
            break
        time.sleep(0.03)
    assert (home / "loaded").exists()
    assert not list(home.rglob("UNTRUSTED")) and not list(home.rglob("BAD"))
    for manual in ("default", name(first)):
        assert tmux("display-message", "-p", "-t", "=" + manual + ":", "#{session_windows}") == b"1"
finally:
    tmux("kill-server")
