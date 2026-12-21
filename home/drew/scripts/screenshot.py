"""On-demand Sway captures. Never stream an unfinished capture to the clipboard."""

from datetime import datetime
from io import BytesIO
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile


def active_outputs():
    data = subprocess.check_output(["swaymsg", "-rt", "get_outputs"])
    return [output for output in json.loads(data) if output["active"]]


def region():
    result = subprocess.run(
        ["slurp"], stdin=subprocess.DEVNULL, capture_output=True, text=True
    )
    if result.returncode == 1 and "selection cancelled" in result.stderr:
        return None
    result.check_returncode()
    geometry = result.stdout.strip()
    match = re.fullmatch(r"(-?\d+),(-?\d+) ([1-9]\d*)x([1-9]\d*)", geometry)
    if not match:
        raise ValueError("Invalid region")
    x, y, width, height = map(int, match.groups())
    right, bottom = x + width, y + height

    # Allow selections across seams and partial gaps, but never capture just
    # the empty space below a shorter display or extend outside the layout.
    rects = [output["rect"] for output in active_outputs()]
    overlaps = any(
        x < r["x"] + r["width"] and right > r["x"]
        and y < r["y"] + r["height"] and bottom > r["y"]
        for r in rects
    )
    if (
        not overlaps
        or x < min(r["x"] for r in rects)
        or y < min(r["y"] for r in rects)
        or right > max(r["x"] + r["width"] for r in rects)
        or bottom > max(r["y"] + r["height"] for r in rects)
    ):
        raise ValueError("Region outside active outputs")
    return geometry


def capture(action):
    args = []
    if action == "output":
        name, = (o["name"] for o in active_outputs() if o["focused"])
        if not name:
            raise ValueError("Missing focused output")
        args = ["-o", name]
    elif action != "panorama":
        geometry = region()
        if geometry is None:
            return None
        args = ["-g", geometry]
    return subprocess.check_output(["grim", *args, "-"])


def check_png(data):
    from PIL import Image

    # Pillow verifies the preceding chunks but stops at the IEND header.
    if not data.endswith(b"\0\0\0\0IEND\xaeB\x60\x82"):
        raise ValueError("Incomplete PNG")
    with Image.open(BytesIO(data), formats=["PNG"]) as image:
        image.verify()


def annotate(data):
    # Save returns the PNG on stdout. Explicit Copy goes through the same
    # validation as Print. Closing the editor produces neither result.
    with tempfile.TemporaryDirectory(dir=os.environ["XDG_RUNTIME_DIR"], prefix="satty-") as tmp:
        env = os.environ | {
            "TMPDIR": tmp, "XDG_CACHE_HOME": tmp, "XDG_STATE_HOME": tmp,
            "XDG_CONFIG_HOME": tmp, "XDG_DATA_HOME": tmp,
        }
        saved = subprocess.check_output([
            "satty", "--filename=-", "--output-filename=-", "--early-exit=all",
            "--actions-on-enter=save-to-file", "--actions-on-escape=exit",
            "--disable-notifications", "--copy-command", 'cat > "$TMPDIR/copy.png"',
        ], input=data, env=env)
        copied = Path(tmp) / "copy.png"
        if saved:
            check_png(saved)
            save(saved)
        elif copied.exists():
            result = copied.read_bytes()
            check_png(result)
            copy(result, "image/png")


def save(data):
    pictures = Path.home() / "pictures"
    pictures.mkdir(exist_ok=True)
    stamp = datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
    # A same-directory hard link publishes the finished file atomically and
    # fails if another capture (or an existing symlink) owns that name.
    with tempfile.NamedTemporaryFile(dir=pictures, prefix=".screenshot-") as tmp:
        tmp.write(data)
        tmp.flush()
        suffix = 0
        while True:
            name = stamp if suffix == 0 else f"{stamp}-{suffix}"
            try:
                os.link(tmp.name, pictures / f"{name}.png")
                return
            except FileExistsError:
                suffix += 1


def copy(data, mime):
    # wl-copy unlinks its buffer before forking the Wayland selection owner.
    subprocess.run(
        ["wl-copy", "--type", mime], input=data, check=True,
        env=os.environ | {"TMPDIR": os.environ["XDG_RUNTIME_DIR"]},
    )


def pick_color():
    # Hyprpicker writes diagnostics to stdout too. Only publish an exact CSS
    # color after a successful selection, without its trailing newline.
    result = subprocess.run(
        ["hyprpicker", "--no-fancy", "--lowercase-hex"], stdout=subprocess.PIPE
    )
    if result.returncode == 2:  # Escape
        return
    result.check_returncode()
    color = result.stdout.strip()
    if not re.fullmatch(rb"#[0-9a-f]{6}", color):
        raise ValueError("Invalid color")
    copy(color, "text/plain;charset=utf-8")


def main(action):
    if action == "color":
        return pick_color()
    if action not in ("panorama", "region", "copy", "annotate", "output"):
        raise ValueError("Unknown screenshot action")
    data = capture(action)
    if data is None:
        return
    check_png(data)
    if action == "annotate":
        annotate(data)
    elif action == "copy":
        copy(data, "image/png")
    else:
        save(data)


if __name__ == "__main__":
    os.umask(0o077)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))
    action = sys.argv[1] if len(sys.argv) == 2 else ""
    try:
        main(action)
    except (OSError, ValueError, KeyError, SyntaxError, subprocess.CalledProcessError):
        message = "Color selection failed." if action == "color" else "Screenshot failed."
        subprocess.run(["notify-send", "Screenshot", message])
        sys.exit(1)
