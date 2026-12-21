"""Run only in the flake check's empty home, bus and headless Wayland session."""

from contextlib import ExitStack
from io import BytesIO
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import time
from unittest import TestCase
from unittest.mock import Mock, patch

from PIL import Image


def wait_for(predicate):
    for _ in range(100):
        if predicate():
            return
        time.sleep(0.05)
    raise AssertionError(f"Timed out waiting for {predicate}")


def run(*args, **kwargs):
    return subprocess.check_output(args, timeout=8, **kwargs)


def sway(*command):
    return run("swaymsg", "-r", *command)


def cursor(*steps):
    sway("; ".join("seat seat0 cursor " + step for step in steps))


def clipboard():
    return run("wl-paste", "-n")


def image(data):
    return Image.open(BytesIO(data)).convert("RGB")


def child(*args, **kwargs):
    process = subprocess.Popen(args, **kwargs)
    stack.callback(process.wait, timeout=3)
    stack.callback(process.kill)
    return process


def event(command):
    seat.stdin.write(command + "\n")
    seat.stdin.flush()
    assert seat.stdout.readline() == "ready\n"


def select(action, *steps):
    process = child("screenshot", action)
    # Slurp dims the background once its selection layer is mapped.
    wait_for(lambda: image(run("grim", "-g", "10,10 1x1", "-")).getpixel((0, 0)) != red)
    time.sleep(0.1)
    if steps:
        cursor("set " + steps[0], "press button1")
        event(f"m {steps[1]} {steps[2]}")
        time.sleep(0.1)
        cursor("release button1")
    else:
        event("k 1 0")  # Escape
    return process


def check_failures():
    helper = runpy.run_path(sys.argv[1])
    raises = TestCase().assertRaises
    with patch("subprocess.run") as slurp, patch("subprocess.check_output") as grab:
        grab.return_value = sway_outputs
        for bad in ("", "garbage", "1,2 0x3", "0,0 1x0", "2000,1100 5x5", "-1,0 5x5"):
            slurp.return_value = subprocess.CompletedProcess(["slurp"], 0, bad, "")
            with raises(ValueError):
                helper["capture"]("copy")
        assert all(call.args[0][0] == "swaymsg" for call in grab.call_args_list)
        slurp.return_value = subprocess.CompletedProcess(["slurp"], 0, "10,10 20x20", "")
        grab.side_effect = [sway_outputs, subprocess.CalledProcessError(1, "grim")]
        with raises(subprocess.CalledProcessError):
            helper["main"]("copy")
        assert all(call.args[0] == ["slurp"] for call in slurp.call_args_list)
        grab.side_effect = None
        grab.return_value = b"[]"
        with raises(ValueError):
            helper["main"]("output")
    for bad in (b"", b"not png", panorama[:-1]):
        with raises((ValueError, OSError, SyntaxError)):
            helper["check_png"](bad)
    # Freeze the clock and collide twice with the panorama.
    clock = Mock()
    clock.now.return_value.strftime.return_value = path.stem
    with patch.dict(helper["save"].__globals__, datetime=clock):
        helper["save"](panorama)
        helper["save"](panorama)
    for suffix in ("-1", "-2"):
        duplicate = pictures / f"{path.stem}{suffix}.png"
        assert duplicate.read_bytes() == panorama
        duplicate.unlink()
    assert clipboard() == b"sentinel" and set(pictures.iterdir()) == {path}


root = Path.cwd()
runtime = root / "runtime"
pictures = root / "home/pictures"
assert Path.home() == root / "home" and Path(os.environ["XDG_RUNTIME_DIR"]) == runtime
assert not any(runtime.iterdir()) and not any(Path.home().iterdir())
assert not {"WAYLAND_DISPLAY", "WAYLAND_SOCKET", "SWAYSOCK", "DISPLAY"} & os.environ.keys()
os.environ["DBUS_SYSTEM_BUS_ADDRESS"] = os.environ["DBUS_SESSION_BUS_ADDRESS"]
red, green, blue = (204, 34, 17), (51, 187, 68), (17, 51, 204)
config = root / "sway.conf"
config.write_text(Path("bindings").read_text() + """
output HEADLESS-1 mode 1920x1200 pos 0 0 bg #cc2211 solid_color
output HEADLESS-2 mode 1920x1080 pos 1920 0 bg #33bb44 solid_color
output HEADLESS-3 mode 1920x1080 pos 3840 0 bg #1133cc solid_color
mouse_warping none
""")

with ExitStack() as stack:
    server = child("sway", "-c", config, env=os.environ | {
        "WLR_BACKENDS": "headless", "WLR_HEADLESS_OUTPUTS": "3", "WLR_RENDERER": "pixman",
    })
    socket = runtime / f"sway-ipc.{os.getuid()}.{server.pid}.sock"
    wait_for(socket.is_socket)
    os.environ["SWAYSOCK"] = str(socket)
    display, = (p for p in runtime.glob("wayland-*") if p.is_socket())
    os.environ["WAYLAND_DISPLAY"] = str(display)
    seat = child("virtual-seat", text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    assert seat.stdout.readline() == "ready\n"
    wait_for(lambda: b'"pointer"' in sway("-t", "get_inputs"))
    sway_outputs = sway("-t", "get_outputs")
    assert len(json.loads(sway_outputs)) == 3
    wait_for(lambda: image(run("grim", "-g", "10,10 1x1", "-")).getpixel((0, 0)) == red)

    run("wl-copy", "--type", "text/plain", input=b"sentinel")
    for action in ("copy", "region", "annotate"):
        assert select(action).wait(timeout=4) == 0
        assert clipboard() == b"sentinel" and not pictures.exists()

    run("screenshot", "panorama")
    path, = pictures.iterdir()
    panorama = path.read_bytes()
    screen = image(panorama)
    assert screen.size == (5760, 1200)
    assert [screen.getpixel((x, 500)) for x in (500, 2500, 4500)] == [red, green, blue]
    assert screen.getpixel((500, 1150)) == red and screen.getpixel((2500, 1150)) == (0, 0, 0)
    assert path.stat().st_mode & 0o777 == 0o600
    check_failures()

    drag = ("1800 900", "299", "99")
    assert select("region", *drag).wait(timeout=4) == 0
    saved, = set(pictures.iterdir()) - {path}
    assert clipboard() == b"sentinel"
    assert select("copy", *drag).wait(timeout=4) == 0
    assert b"image/png" in run("wl-paste", "--list-types")
    region = image(clipboard())
    assert region.size == (300, 100), region.size
    assert [region.getpixel((x, 10)) for x in (0, 119, 120, 299)] == [red, red, green, green]
    assert region.tobytes() == image(saved.read_bytes()).tobytes()
    assert path.read_bytes() == panorama

    for number, color, height in [(2, green, 1080), (3, blue, 1080), (1, red, 1200)]:
        before = set(pictures.iterdir())
        sway("focus output HEADLESS-" + str(number))
        event("k 99 8")  # KEY_SYSRQ with Mod1 on the real US keymap.
        wait_for(lambda: bool(set(pictures.glob("*.png")) - before))
        new, = set(pictures.iterdir()) - before
        output = image(new.read_bytes())
        assert output.size == (1920, height) and output.getpixel((500, 500)) == color
        assert clipboard() == saved.read_bytes()

    for key in ("Escape", "Return", "Copy"):
        before = set(pictures.iterdir())
        editor = select("annotate", "150 200", "799", "499")
        wait_for(lambda: b"satty" in sway("-t", "get_tree").lower())
        time.sleep(0.3)
        if key == "Return":
            event("k 48 0")  # B selects the brush.
            cursor("set 900 550", "press button1")
            event("m 120 80")
            cursor("release button1")
        event({"Escape": "k 1 0", "Return": "k 28 0", "Copy": "k 46 4"}[key])
        assert editor.wait(timeout=6) == 0
        assert not list(runtime.glob("satty-*"))
        if key == "Copy":
            assert image(clipboard()).size == (800, 500)
            assert set(pictures.iterdir()) == before
            continue
        assert clipboard() == saved.read_bytes()
        if key == "Escape":
            assert set(pictures.iterdir()) == before
        else:
            annotated, = set(pictures.iterdir()) - before
            result = image(annotated.read_bytes())
            assert result.size == (800, 500) and result.getpixel((10, 10)) == red
            assert len(result.getcolors(800 * 500)) > 1
    before = set(pictures.iterdir())
    previous = clipboard()
    for cancel in (True, False):
        cursor("set 2500 500")
        picker = child("screenshot", "color")
        # Wait for the picker lens on the second synthetic output.
        wait_for(lambda: len(image(run("grim", "-g", "2350,350 300x300", "-"))
                             .getcolors(90000)) > 1)
        if cancel:
            event("k 1 0")
        else:
            cursor("press button1", "release button1")
        assert picker.wait(timeout=4) == 0
        assert clipboard() == (previous if cancel else b"#33bb44")
        assert set(pictures.iterdir()) == before
    assert b"text/plain" in run("wl-paste", "--list-types")
    run("wl-copy", "--clear")
