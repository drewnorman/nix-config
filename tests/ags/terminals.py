"""Sample blank windows only on the desktop check's private headless outputs."""

import json
import os
from pathlib import Path
import subprocess
import time
import tomllib

root = Path.cwd()
assert root == Path.home() == Path(os.environ["XDG_RUNTIME_DIR"])
assert (root / "ags/fixture.ts").is_file() and Path(os.environ["SWAYSOCK"]).parent == root
display = root / os.environ["WAYLAND_DISPLAY"]
assert display.parent == root and display.is_socket()


def sway(*args):
    return json.loads(subprocess.check_output(["swaymsg", "-r", *args], timeout=2))


def wait_for(predicate):
    for _ in range(80):
        if predicate():
            return
        time.sleep(0.04)
    raise AssertionError(f"Timed out at line {predicate.__code__.co_firstlineno}")


outputs = sway("-t", "get_outputs")
assert {o["name"] for o in outputs} == {"HEADLESS-1", "HEADLESS-2", "HEADLESS-3"}
rect = next(o["rect"] for o in outputs if o["focused"])
point = f'{rect["x"] + 640},{rect["y"] + 360} 1x1'


def pixel():
    data = subprocess.check_output(["grim", "-t", "ppm", "-g", point, "-"], timeout=2)
    assert data.startswith(b"P6") and len(data) < 40
    return tuple(data[-3:])


config = tomllib.loads(Path("alacritty.toml").read_text())
solid = tuple(bytes.fromhex(config["colors"]["primary"]["background"][1:]))
alpha = config["window"]["opacity"]
backdrop = (0, 0, 0)  # No wallpaper in the headless session.
tiled = tuple(round(a * alpha + b * (1 - alpha)) for a, b in zip(solid, backdrop))


def expect(color):
    wait_for(lambda: all(abs(a - b) <= 1 for a, b in zip(pixel(), color)))


expect(solid)  # Existing floating terminal at AGS startup.
for action, color in [
    ("floating disable", tiled),
    ("fullscreen enable", solid),
    ("fullscreen disable", tiled),
    ("floating enable", solid),
    ("fullscreen enable", solid),
    ("fullscreen disable", solid),
    ("floating disable", tiled),
    ("move scratchpad", backdrop),
    ("scratchpad show", solid),
    ("floating disable", tiled),
]:
    print(action, color, flush=True)
    assert sway(action)[0]["success"]
    expect(color)
