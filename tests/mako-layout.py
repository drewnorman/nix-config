"""Exercise the real Mako daemon on the theme check's disposable display."""

from io import BytesIO
import os
from pathlib import Path
import re
import subprocess
import time

from PIL import Image, ImageChops

assert Path(os.environ["XDG_RUNTIME_DIR"]) == Path(os.environ["TMPDIR"]) / "runtime"


def frame():
    return Image.open(BytesIO(subprocess.check_output(["grim", "-t", "ppm", "-"]))).convert("RGB")


background = frame()


def stack(count):
    # Each run of nonempty rows is one card or the overflow indicator.
    end = time.monotonic() + 2
    while True:
        diff = ImageChops.difference(frame(), background)
        rows = bytes(diff.getprojection()[1])
        spans = [run.span() for run in re.finditer(rb"\x01+", rows)]
        if len(spans) == count:
            break
        if time.monotonic() >= end:
            raise AssertionError(f"Expected {count} cards, found {spans}")
        time.sleep(0.05)

    if not spans:
        return []
    assert spans[0][0] == 16, spans
    for (_, bottom), (top, _) in zip(spans, spans[1:]):
        assert top - bottom == 8, spans
    for top, bottom in spans:
        left, _, right, _ = diff.crop((0, top, diff.width, bottom)).getbbox()
        assert (left, right - left) == (16, 340), (left, right)
    return [bottom - top for top, bottom in spans]


def notify(*args):
    subprocess.run(["notify-send", *args], check=True)


def active_at(seconds):
    time.sleep(max(0, start + seconds - time.monotonic()))
    return subprocess.check_output(["makoctl", "list"], text=True)


# A client timeout of zero requests persistence. An omitted timeout delegates
# to the daemon, which should expire ordinary messages after six seconds.
notify("-u", "critical", "Critical message")
notify("-t", "0", "Persistent message")
notify("Ordinary message")
start = time.monotonic()
notify("-t", "1000", "Brief message")
assert "Brief message" in active_at(0)
assert "Brief message" not in active_at(2)
assert "Ordinary message" in active_at(5)
remaining = active_at(7)
assert "Ordinary message" not in remaining
assert "Critical message" in remaining and "Persistent message" in remaining
subprocess.run(["makoctl", "dismiss", "--all"], check=True)
stack(0)

notify("-t", "0", "Theme test", "A short body")
(short,) = stack(1)
long_body = "A long notification body. " * 60
notify("-t", "0", "Long message", long_body)
tall, previous = stack(2)
assert previous == short and short < tall <= 120, (short, tall)
notify("-t", "0", "Another long message", long_body)
first, second, overflow = stack(3)
assert first == second == tall and overflow < short, (first, second, overflow)
print("Mako top-left stack, overflow and expiration passed")
