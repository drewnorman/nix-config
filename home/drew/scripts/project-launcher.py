"""Select worktrees under ~/code without evaluating project configuration."""

import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time


def repositories(code):
    def scan(parent, depth):
        try:
            children = list(parent.iterdir())
        except OSError:
            return
        for path in children:
            if path.name.startswith(".") or path.is_symlink() or not path.is_dir():
                continue
            marker = path / ".git"
            if marker.is_dir() or marker.is_file():
                yield path
            elif depth > 1 and path.name not in ("vendor", "node_modules"):
                yield from scan(path, depth - 1)

    roots = Path.home() / ".config/workstation/project-roots"
    try:
        names = roots.read_text().splitlines()
    except FileNotFoundError:
        names = ["personal"]
    # Only allow explicitly listed, immediate children of ~/code.
    for name in dict.fromkeys(names):
        if not name or name.startswith(".") or "/" in name or not name.isprintable():
            raise RuntimeError("Invalid project root in private configuration")
        root = code / name
        if not root.is_symlink():
            yield from scan(root, 3)


def session_name(path):
    slug = re.sub("[^a-zA-Z0-9_-]+", "-", path.name).strip("-")[:24]
    digest = hashlib.sha256(os.fsencode(path)).hexdigest()[:16]
    return f"project-{slug}-{digest}"


def ranked(code, sessions, focused):
    # --all avoids zoxide's stale-directory cleanup. Only discovered roots
    # can become choices, regardless of what the database contains.
    query = subprocess.run(
        ["zoxide", "query", "--list", "--all"], capture_output=True, timeout=3
    )
    recent = {}
    for i, line in enumerate(query.stdout.split(b"\n")):
        path = Path(os.fsdecode(line))
        if path.is_relative_to(code):
            for parent in (path, *path.parents):
                recent.setdefault(parent, i)

    def priority(path):
        name = session_name(path)
        return (
            name != focused,
            name not in sessions,
            -sessions.get(name, ("", 0))[1],
            recent.get(path, len(query.stdout)),
            str(path).casefold(),
        )

    return sorted(repositories(code), key=priority)


def label(path):
    # Keep control characters and undecodable bytes out of the terminal.
    return "".join(c if c.isprintable() else ascii(c)[1:-1] for c in str(path))


def choose(code, projects, sessions, focused):
    rows = []
    for index, path in enumerate(projects):
        name = session_name(path)
        state = "focused" if name == focused else "session" if name in sessions else ""
        rows.append(f"{index}\t{state:8} {label(path.relative_to(code))}\n")
    if not rows:
        raise RuntimeError("No local repositories found")

    result = subprocess.run(
        [
            "fzf", "--layout=reverse", "--scheme=path", "--no-multi",
            "--delimiter=\\t", "--with-nth=2..", "--accept-nth=1",
            "--expect=ctrl-s,ctrl-e", "--prompt=Project > ",
            "--header=Enter open   Ctrl-S new shell   Ctrl-E Neovim   Esc cancel",
        ],
        input="".join(rows), stdout=subprocess.PIPE, text=True,
        env=os.environ | {"FZF_DEFAULT_OPTS": "", "FZF_DEFAULT_OPTS_FILE": ""},
    )
    if result.returncode in (1, 130):
        return None
    result.check_returncode()
    key, index = result.stdout.splitlines()
    return projects[int(index)], key


def tmux(*args, cwd=None):
    return subprocess.check_output(["tmux", *args], cwd=cwd, timeout=5).removesuffix(b"\n")


def managed_sessions():
    result = subprocess.run(
        ["tmux", "list-sessions", "-f", "#{==:#{@drew_project},1}",
         "-F", "#{session_id} #{session_activity} #{session_name}"],
        capture_output=True, timeout=5,
    )
    # With no server running the first selection will create it. new-session
    # (without -A) also refuses to adopt a manual session with the same name.
    sessions = {}
    for line in os.fsdecode(result.stdout).splitlines():
        sid, activity, name = line.split(" ", 2)
        sessions[name] = (sid, int(activity))
    return sessions


def open_session(path, key):
    name = session_name(path)
    existing = managed_sessions().get(name)
    if existing:
        sid = existing[0]
        if tmux("display-message", "-p", "-t", sid + ":", "#{session_path}") != os.fsencode(path):
            raise RuntimeError("Project session directory changed")
    else:
        # Pass the root as the client's working directory. tmux interprets
        # literal -c arguments as formats, including #S and #{...} in paths.
        sid = tmux(
            "new-session", "-d", "-s", name, "-P", "-F", "#{session_id}",
            ";", "set-option", "-t", name, "@drew_project", "1", cwd=path,
        ).decode()

    if key == "ctrl-e" or (existing and key == "ctrl-s"):
        args = ["new-window", "-t", sid + ":", "-c", "#{session_path}"]
        if key == "ctrl-e":
            # Fish normally evaluates direnv at the first prompt. The editor
            # starts before that prompt, so ask direnv for its trusted export.
            args += ["fish", "-i", "-C", "direnv export fish | source; exec nvim ."]
        tmux(*args)
    return sid


def terminals():
    def walk(node):
        if node.get("app_id") == "Alacritty":
            yield node["pid"], (node["id"], node["focused"])
        for child in node["nodes"] + node["floating_nodes"]:
            yield from walk(child)

    tree = subprocess.check_output(["swaymsg", "-rt", "get_tree"], timeout=3)
    return dict(walk(json.loads(tree)))


def project_windows():
    # A title, app_id or initial session may be stale after switch-client.
    # Match the current tmux client's process ancestry to a Wayland window.
    windows = terminals()
    clients = tmux("list-clients", "-F", "#{client_pid} #{session_id}")
    for row in clients.decode().splitlines():
        pid, sid = row.split()
        pid = int(pid)
        while pid > 1:
            if pid in windows:
                yield sid, *windows[pid]
                break
            try:
                pid = int(Path(f"/proc/{pid}/stat").read_bytes().rsplit(b") ", 1)[1].split()[1])
            except OSError:
                break


def show_session(sid):
    for session, window, _ in project_windows():
        if session == sid:
            subprocess.run(["swaymsg", "-q", f"[con_id={window}] focus"], check=True, timeout=3)
            return

    terminal = subprocess.Popen(
        ["alacritty", "-e", "tmux", "attach-session", "-t", sid],
        start_new_session=True, stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    # Hold the launcher lock until another invocation can see this client.
    for _ in range(60):
        if terminal.poll() is not None:
            raise RuntimeError("Could not attach project terminal")
        if any(session == sid for session, _, _ in project_windows()):
            return
        time.sleep(0.05)
    raise RuntimeError("Project terminal did not appear")


def pick(focused):
    code = Path.home() / "code"
    sessions = managed_sessions()
    selection = choose(code, ranked(code, sessions, focused), sessions, focused)
    if selection is None:
        return
    path, key = selection
    if path not in repositories(code):
        raise RuntimeError("Project is no longer available")
    show_session(open_session(path, key))


def launch():
    with (Path(os.environ["XDG_RUNTIME_DIR"]) / "project-launcher.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        # Capture focus before mapping the floating picker.
        names = {sid: name for name, (sid, _) in managed_sessions().items()}
        focused = ""
        if names:
            focused = next((names[s] for s, _, active in project_windows() if active and s in names), "")
        subprocess.run([
            "alacritty", "--class", "drew-project-picker", "-T", "Projects",
            "--option", "window.opacity=1.0",
            "-e", sys.executable, "-I", __file__, "--pick", focused,
        ], check=True)


if __name__ == "__main__":
    try:
        if sys.argv[1:2] == ["--pick"]:
            pick(sys.argv[2])
        else:
            launch()
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        message = str(error) if isinstance(error, RuntimeError) else "Could not open project"
        subprocess.run(["notify-send", "Project launcher", message])
        sys.exit(1)
