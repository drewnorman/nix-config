"""Opt-in Wayland clipboard history. The user service owns all history files."""

import fcntl
import hashlib
import io
import os
import re
import resource
import secrets
import signal
import sqlite3
import subprocess
import sys
import tempfile
from contextlib import ExitStack
from pathlib import Path

UNIT = "drew-clipboard.service"
RUNTIME = Path(os.environ["XDG_RUNTIME_DIR"])
DIRECTORY = RUNTIME / "drew-clipboard"
DB = DIRECTORY / "history.sqlite"
MIB = 1024 * 1024
MAX_ITEM = 16 * MIB
MAX_TOTAL = 64 * MIB
MAX_ENTRIES = 100
FORMATS = {"image/png": "PNG", "image/jpeg": "JPEG", "image/gif": "GIF", "image/webp": "WEBP"}


def database(create=False):
    # Only the initial handshake may create a database. A stale picker or
    # late write must never recreate history after the service has stopped.
    db = sqlite3.connect(DB.as_uri() + ("?mode=rwc" if create else "?mode=rw"), uri=True)
    db.executescript("PRAGMA temp_store=MEMORY; PRAGMA journal_mode=MEMORY; PRAGMA secure_delete=ON;")
    if create:
        db.execute("""CREATE TABLE entries (
            token TEXT UNIQUE, digest BLOB UNIQUE, mime TEXT, data BLOB, label TEXT, thumbnail BLOB
        )""")
    return db


def preview(mime, data):
    if mime == "text/plain;charset=utf-8":
        if b"\0" in data:
            return
        line = " ".join(data.decode("utf-8")[:512].split())
        # Wofi's image parser also recognizes directives embedded in text.
        line = re.sub(r"(img(?:-base64)?(?:-noscale)?|text):", r"\1" + "\u200b:", line)
        return (line or "[Whitespace]"), b""

    if mime not in FORMATS:
        return
    from PIL import Image

    with Image.open(io.BytesIO(data), formats=[FORMATS[mime]]) as image:
        if image.width * image.height > 32_000_000:
            return
        label = f"Image {image.width}×{image.height} {image.format}"
        image.thumbnail((88, 64))
        thumb = image.convert("RGBA")
        thumb.info.clear()
        out = io.BytesIO()
        thumb.save(out, format="PNG")
        return label, out.getvalue()


def store():
    if os.environ.get("RUNTIME_DIRECTORY") != str(DIRECTORY):
        raise SystemExit(1)
    state = os.environ.get("CLIPBOARD_STATE")
    if state == "ready":
        database(create=True).close()
        os.execlp("systemd-notify", "systemd-notify", "--ready")
    if state != "data":
        return
    # Bound a stalled clipboard owner and reject oversize items, never truncate.
    signal.alarm(5)
    data = sys.stdin.buffer.read(MAX_ITEM + 1)
    signal.alarm(0)
    if not data or len(data) > MAX_ITEM:
        return
    mime = os.environ["HISTORY_MIME"]
    item = preview(mime, data)
    if not item:
        return
    with database() as db:
        db.execute(
            "INSERT OR REPLACE INTO entries VALUES (?, ?, ?, ?, ?, ?)",
            (secrets.token_hex(16), hashlib.sha256(data).digest(), mime, data, *item),
        )
        size = 0
        for n, (row, length) in enumerate(
            db.execute(
                "SELECT rowid, length(data) + length(CAST(label AS BLOB)) + length(thumbnail) FROM entries ORDER BY rowid DESC"
            )
        ):
            size += length
            if n >= MAX_ENTRIES or size > MAX_TOTAL:
                db.execute("DELETE FROM entries WHERE rowid <= ?", (row,))
                break


def notify(message):
    subprocess.run(["notify-send", "Clipboard history", message], check=False, stderr=subprocess.DEVNULL)


def select():
    # Wofi gets only previews. Keep its caches, settings and any diagnostics
    # away from persistent storage. Return only an opaque token over the pipe.
    db = database()
    rows = db.execute("SELECT token, label, thumbnail FROM entries ORDER BY rowid DESC").fetchall()
    db.close()
    if not rows:
        notify("No entries yet.")
        return
    for key in ("HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "TMPDIR"):
        os.environ[key] = str(DIRECTORY)
    os.environ.update(GSETTINGS_BACKEND="memory", GDK_BACKEND="wayland")
    with ExitStack() as stack:
        lines = []
        descriptors = []
        for _, label, thumbnail in rows:
            line = "text:" + label
            if thumbnail:
                # Wofi's base64 loader can miss small PNGs. Use anonymous
                # runtime files, referenced only by inherited descriptors.
                image = stack.enter_context(tempfile.TemporaryFile(dir=DIRECTORY))
                image.write(thumbnail)
                image.seek(0)
                descriptors.append(image.fileno())
                line = f"img-noscale:/proc/self/fd/{image.fileno()}:" + line
            lines.append(line)
        result = subprocess.run(
            [
                "wofi",
                "--dmenu",
                "--conf=/dev/null",
                "--style=" + os.environ["HISTORY_STYLE"],
                "--cache-file=/dev/null",
                "--define=dmenu-print_line_num=true",
                "--no-custom-entry",
                "--insensitive",
                "--allow-images",
                "--define=parse_search=true",
                "--prompt=Clipboard history",
                "--width=600",
                "--lines=5",
                "--hide-scroll",
                "--define=key_down=Control_L-j",
                "--define=key_up=Control_L-k",
            ],
            input="\n".join(lines).encode(),
            check=False,
            pass_fds=descriptors,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        )
    index = result.stdout.strip()
    if result.returncode == 0 and index.isdigit() and int(index) < len(rows):
        print(rows[int(index)][0])


def pick():
    if not DB.exists():
        notify("History is off. Use the clipboard icon in the bar to start it.")
        return
    # Requisite never pulls in the recorder. A fixed unit name prevents two
    # open pickers. The service can kill the entire UI, including its previews.
    result = subprocess.run(
        [
            "systemd-run",
            "--user",
            "--quiet",
            "--collect",
            "--pipe",
            "--wait",
            "--unit=drew-clipboard-picker.service",
            "--property=Requisite=" + UNIT,
            "--property=After=" + UNIT,
            "--property=LimitCORE=0",
            "--property=CoredumpFilter=0x0",
            "--property=TimeoutStopSec=1s",
            os.path.realpath(os.environ["HISTORY_COMMAND"]),
            "select",
        ],
        check=False,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )
    token = result.stdout.strip()
    if result.returncode or not re.fullmatch(rb"[a-f0-9]{32}", token):
        return
    # Resolve again after selection. Clear, eviction and a new session all
    # invalidate the token. The ordinary clipboard owner outlives the history.
    with (RUNTIME / "drew-clipboard.lock").open("a") as gate:
        fcntl.flock(gate, fcntl.LOCK_EX | fcntl.LOCK_NB)
        row = database().execute("SELECT mime, data FROM entries WHERE token=?", (token.decode(),)).fetchone()
    if row:
        os.environ["TMPDIR"] = str(RUNTIME)
        subprocess.run(["wl-copy", "--type", row[0]], input=row[1], check=True, timeout=2)


def main(action):
    os.umask(0o077)
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    if action == "store":
        store()
    elif action == "select":
        select()
    elif action == "pick":
        pick()
    elif action in ("start", "stop", "clear"):
        verb = "try-restart" if action == "clear" else action
        subprocess.run(["systemctl", "--user", verb, UNIT], check=True)
    else:
        raise SystemExit("Usage: clipboard-history {start|stop|clear|pick}")


if __name__ == "__main__":
    try:
        main(sys.argv[1] if len(sys.argv) == 2 else "")
    except (OSError, ValueError, sqlite3.Error, subprocess.SubprocessError):
        # Neither arbitrary clipboard bytes nor decoder errors belong in logs.
        if sys.argv[1:] in (["pick"], ["start"], ["stop"], ["clear"]):
            notify("Clipboard history action failed.")
        sys.exit(1)
