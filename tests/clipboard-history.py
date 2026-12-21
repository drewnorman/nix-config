"""This test runs only inside the disposable NixOS VM."""

import io
import os
import sqlite3
import subprocess
import time
from pathlib import Path

from PIL import Image

runtime = Path(os.environ["XDG_RUNTIME_DIR"])
assert Path("/run/clipboard-test-vm").is_file() and Path.home() == Path("/home/alice")
assert runtime == Path("/run/user/1000") and not list(runtime.glob("wayland-*"))
directory = runtime / "drew-clipboard"
db = directory / "history.sqlite"
unit = "drew-clipboard.service"
picker = "drew-clipboard-picker.service"


def run(*args, **kwargs):
    return subprocess.run(args, timeout=10, check=True, stdout=subprocess.PIPE, **kwargs).stdout


def wait(condition):
    for _ in range(120):
        if condition():
            return
        time.sleep(0.05)
    raise AssertionError(condition)


def ctl(*args):
    return run("systemctl", "--user", *args)


def active(service):
    return ctl("show", "-p", "ActiveState", "--value", service).strip() == b"active"


def history(action):
    run("clipboard-history", action)


def entries():
    with sqlite3.connect(db.as_uri() + "?mode=ro", uri=True) as connection:
        return connection.execute("SELECT data, label, thumbnail FROM entries ORDER BY rowid DESC").fetchall()


def copy(data, mime="text/plain", *args):
    run("wl-copy", "--type", mime, *args, input=data)


def paste(mime="text/plain"):
    return run("wl-paste", "--no-newline", "--type", mime)


def open_picker(check_image=False):
    run("wtype", "-M", "alt", "-k", "v", "-m", "alt", "-s", "100")
    wait(lambda: active(picker))
    wait(lambda: subprocess.call(["pgrep", "-f", "wofi.*--dmenu"], stdout=subprocess.DEVNULL) == 0)
    time.sleep(0.5)
    # The synthetic orange thumbnail must actually appear on the VM output.
    if check_image:
        for _ in range(16):
            frame = Image.open(io.BytesIO(run("grim", "-"))).convert("RGB")
            colors = sorted(frame.getcolors(100000), reverse=True)
            if any(color == (255, 165, 0) and n > 400 for n, color in colors):
                break
            time.sleep(0.2)
        else:
            raise AssertionError((colors[:12], active(picker)))


def choose(query):
    open_picker()
    run("wtype", "-s", "150", query, "-s", "300", "-k", "Return", "-s", "100")
    wait(lambda: not active(picker))


def off():
    return not directory.exists() and not active(unit) and not active(picker)


os.environ.update(WLR_BACKENDS="headless", WLR_RENDERER="pixman", WLR_LIBINPUT_NO_DEVICES="1")
with open("sway.log", "w") as log:
    server = subprocess.Popen(
        ["sway", "-c", str(Path("sway.conf").absolute())], stdout=log, stderr=subprocess.STDOUT
    )
socket = runtime / f"sway-ipc.{os.getuid()}.{server.pid}.sock"
wait(socket.is_socket)
(display,) = [p for p in runtime.glob("wayland-*") if p.is_socket()]
os.environ.update(WAYLAND_DISPLAY=display.name, SWAYSOCK=str(socket))
ctl("import-environment", "WAYLAND_DISPLAY", "SWAYSOCK")
# Keep a keyboard connected while clients establish their Wayland seats.
keyboard = subprocess.Popen(["wtype", "-M", "shift", "-m", "shift", "-s", "90000"], stdout=subprocess.DEVNULL)
ctl("start", "sway-session.target")
assert off()
copy(b"before-start")
history("clear")
history("pick")
assert off() and paste() == b"before-start"
history("start")
assert active(unit) and entries() == [] and paste() == b"before-start"
assert directory.stat().st_mode & 0o777 == 0o700 and db.stat().st_mode & 0o077 == 0
copy(b"primary-selection", "text/plain", "--primary")
copy(b"synthetic-secret", "text/plain", "--sensitive")
copy(b"unsupported", "application/octet-stream")
copy(b"invalid", "image/png")
copy(b"bad\xff")
text = b"Needle\nsecond line :img:/private:<b>literal</b>\n"
copy(text)
wait(lambda: entries())
assert len(entries()) == 1 and entries()[0][0] == text and ":img:" not in entries()[0][1]
buf = io.BytesIO()
Image.new("RGB", (220, 120), "orange").save(buf, format="PNG")
png = buf.getvalue()
copy(png, "image/png")
wait(lambda: len(entries()) == 2)
data, label, preview = entries()[0]
assert data == png and label == "Image 220×120 PNG"
thumb = Image.open(io.BytesIO(preview))
assert thumb.width <= 88 and thumb.height <= 64 and thumb.getpixel((0, 0))[:3] == (255, 165, 0)
print("Opt-in, filtering, image previews and permissions passed")
open_picker(check_image=True)
run("wtype", "-s", "150", "-k", "Escape", "-s", "100")
wait(lambda: not active(picker))
assert paste("image/png") == png
choose("needle")
wait(lambda: entries()[0][0] == text)
assert len(entries()) == 2 and paste() == text
choose("image")
wait(lambda: entries()[0][0] == png)
assert paste("image/png") == png
open_picker()
history("clear")
wait(lambda: not active(picker))
assert active(unit) and not entries() and paste("image/png") == png
copy(b"x" * (16 * 1024 * 1024 + 1))
copy(b"after-clear")
wait(lambda: entries())
assert [row[0] for row in entries()] == [b"after-clear"]
history("stop")
assert off() and paste() == b"after-clear"
print("Alt+V, cancel, search, exact bytes, deduplication, Clear and Stop passed")

run("wl-copy", "--clear")
history("start")
copy(b"lock-test")
wait(lambda: entries())
open_picker()
subprocess.run(["lock-screen"], stdout=subprocess.DEVNULL, check=True, timeout=10)
wait(off)
history("start")
assert off()
run("pkill", "-USR1", "-x", "swaylock")
wait(lambda: subprocess.call(["flock", "-n", runtime / "drew-clipboard.lock", "true"]) == 0)
assert off() and paste() == b"lock-test"
history("start")
copy(b"stop-on-failure")
wait(lambda: entries())
open_picker()
ctl("kill", "--signal=KILL", "--kill-whom=main", unit)
wait(off)
ctl("reset-failed", unit)
ctl("set-environment", "WAYLAND_DISPLAY=missing-wayland")
assert subprocess.call(["systemctl", "--user", "start", unit]) != 0
wait(off)
ctl("import-environment", "WAYLAND_DISPLAY")
ctl("reset-failed", unit)
history("start")
copy(b"end-session")
wait(lambda: entries())
ctl("stop", "sway-session.target")
wait(off)
ctl("start", "sway-session.target")
assert off() and paste() == b"end-session"
assert not list(Path.home().rglob("*wofi*")) and not list(Path.home().rglob("*.sqlite"))
assert not list(runtime.glob("wl-copy-buffer-*"))
# Simulate lock-screen's emergency revocation when systemctl is unavailable.
history("start")
db.unlink()
copy(b"revoked")
wait(off)
ctl("reset-failed", unit)
keyboard.terminate()
# Confirm losing the compositor itself also stops an active recorder.
history("start")
copy(b"compositor-exit")
wait(lambda: entries())
server.terminate()
server.wait(timeout=5)
wait(off)
print("Lock, inhibited start, unlock, crash, failed start, logout and cleanup passed")
