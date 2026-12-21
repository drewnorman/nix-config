"""Exercise real bindings only in the flake check's disposable Sway session."""

from contextlib import ExitStack
import json
import os
from pathlib import Path
import subprocess
import time

root = Path.cwd()
runtime = root / "runtime"
assert Path.home() == root / "home" and Path(os.environ["XDG_RUNTIME_DIR"]) == runtime
assert not any(runtime.iterdir()) and not any(Path.home().iterdir())
assert not {"WAYLAND_DISPLAY", "WAYLAND_SOCKET", "SWAYSOCK", "DISPLAY"} & os.environ.keys()
os.environ["DBUS_SYSTEM_BUS_ADDRESS"] = os.environ["DBUS_SESSION_BUS_ADDRESS"]


def child(*args, **kwargs):
    process = subprocess.Popen(args, **kwargs)
    stack.callback(process.wait, timeout=3)
    stack.callback(process.kill)
    return process


def wait_for(predicate):
    for _ in range(100):
        if predicate():
            return
        time.sleep(0.03)
    raise AssertionError(f"Timeout at line {predicate.__code__.co_firstlineno}")


def sway(*args):
    return json.loads(subprocess.check_output(["swaymsg", "-r", *args], timeout=3))


def mode():
    return sway("-t", "get_binding_state")["name"]


def workspace():
    return next(w for w in sway("-t", "get_workspaces") if w["focused"])


def windows(output=None):
    def walk(node):
        if node.get("app_id"):
            yield node["app_id"], node
        for item in node["nodes"] + node["floating_nodes"]:
            yield from walk(item)

    tree = sway("-t", "get_tree")
    if output:
        tree = next(node for node in tree["nodes"] if node["name"] == output)
    return dict(walk(tree))


# Linux key codes and XKB modifier masks, using the same US keymap as the laptop.
ALT, SHIFT = 8, 1
commands = Path.home() / "commands"


def key(code, modifiers=0, action="k"):
    seat.stdin.write(f"{action} {code} {modifiers}\n")
    seat.stdin.flush()
    assert seat.stdout.readline() == "ready\n"


def check_shortcuts():
    commands.touch()
    key(25, ALT)  # P
    wait_for(lambda: "project-launcher" in commands.read_text())
    key(47, ALT)  # V
    wait_for(lambda: "clipboard-history pick" in commands.read_text())
    for code, action in [(30, "panorama"), (19, "region"), (46, "color")]:
        key(25, ALT | SHIFT, "d")  # Hold P while pressing A, R or C.
        key(code, ALT | SHIFT)
        key(25, 0, "u")
        wait_for(lambda: f"screenshot {action}" in commands.read_text())
        assert mode() == "default"
    assert commands.read_text().splitlines() == [
        "project-launcher", "clipboard-history pick", "screenshot panorama",
        "screenshot region", "screenshot color",
    ]


def check_hardware():
    level = Path.home() / "level"
    level.write_text("1200")
    panel = "brightnessctl -d intel_backlight "
    reads = [panel + "max", panel + "get"]
    actions = {
        115: "wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+",
        114: "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",
        113: "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle",
        248: "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle",
        164: "playerctl play-pause",
        201: "playerctl pause",
        165: "playerctl previous",
        163: "playerctl next",
        166: "playerctl stop",
        225: panel + "-q set +5%",
    }
    commands.write_text("")
    expected = []
    for code, command in actions.items():
        key(code)
        expected.append(command)
        wait_for(lambda: commands.read_text().splitlines() == expected)
    key(224)
    expected.extend([*reads, panel + "-q --min-value=970 set 5%-"])
    wait_for(lambda: commands.read_text().splitlines() == expected)

    # Check completion synchronously when the dimmer should make no write.
    for value in ("970", "300"):
        level.write_text(value)
        commands.write_text("")
        subprocess.run(["dim-panel"], check=True)
        assert commands.read_text().splitlines() == reads

    # Failed lookups must not select a different target or issue a fallback write.
    unavailable = Path.home() / "unavailable"
    unavailable.touch()
    commands.write_text("")
    for code in (113, 248, 164):
        key(code)
        wait_for(lambda: actions[code] in commands.read_text())
    assert subprocess.run(["dim-panel"]).returncode != 0
    assert commands.read_text().splitlines() == [actions[113], actions[248], actions[164], reads[0]]
    unavailable.unlink()

    # Sway launches each command asynchronously, including the last volume repeat.
    commands.write_text("")
    for code in (248, 164, 115, 225):
        key(code, action="d")
        time.sleep(0.8)
        key(code, action="u")
    calls = commands.read_text().splitlines()
    assert calls.count(actions[248]) == calls.count(actions[164]) == 1, calls
    assert calls.count(actions[115]) > 1 and calls.count(actions[225]) > 1, calls


def check_windows():
    sway("workspace number 1")
    for name in ("one", "two"):
        child("alacritty", "--class", name, "-e", "sleep", "30")
        wait_for(lambda: windows().get(name, {}).get("focused"))

    key(33, ALT, "d")  # Holding F must not toggle fullscreen repeatedly.
    wait_for(lambda: windows()["two"]["fullscreen_mode"] == 1)
    time.sleep(0.75)
    key(33, 0, "u")
    assert windows()["two"]["fullscreen_mode"] == 1
    key(33, ALT)
    wait_for(lambda: windows()["two"]["fullscreen_mode"] == 0)

    before = windows()["two"]["rect"]
    key(19, ALT)  # R
    assert mode() == "resize"
    key(35)  # H
    wait_for(lambda: windows()["two"]["rect"]["width"] < before["width"])
    key(106)  # Right
    wait_for(lambda: windows()["two"]["rect"]["width"] == before["width"])
    key(1)  # Escape
    assert mode() == "default"

    key(57, ALT | SHIFT)  # Space
    wait_for(lambda: windows()["two"]["type"] == "floating_con")
    key(57, ALT)
    wait_for(lambda: windows()["one"]["focused"])
    key(57, ALT)
    wait_for(lambda: windows()["two"]["focused"])
    key(19, ALT)
    height = windows()["two"]["rect"]["height"]
    key(103)  # Up
    wait_for(lambda: windows()["two"]["rect"]["height"] < height)
    key(36)  # J
    wait_for(lambda: windows()["two"]["rect"]["height"] == height)
    key(28)  # Return
    assert mode() == "default"
    key(19, ALT)
    key(19, ALT)
    assert mode() == "default"
    key(57, ALT | SHIFT)
    wait_for(lambda: windows()["two"]["type"] == "con")

    key(12, ALT | SHIFT)  # Minus
    wait_for(lambda: windows()["one"]["focused"] and not windows()["two"]["visible"])
    for visible in (True, False, True):
        key(12, ALT)
        wait_for(lambda: windows()["two"]["visible"] == visible)
    key(57, ALT | SHIFT)
    wait_for(lambda: windows()["two"]["type"] == "con")


def check_workspaces():
    key(5, ALT)  # Empty workspace 4
    assert workspace()["num"] == 4
    for code, modifiers in [(33, ALT), (57, ALT | SHIFT), (57, ALT), (12, ALT | SHIFT)]:
        key(code, modifiers)
    assert workspace()["num"] == 4
    key(15, ALT)  # Tab
    wait_for(lambda: workspace()["num"] == 1)
    ids = {name: w["id"] for name, w in windows().items()}
    assert set(ids) == {"one", "two"}
    for count, cycle in [(3, [2, 3, 1]), (2, [2, 1]), (1, [1])]:
        if count < 3:
            sway(f"output HEADLESS-{count + 1} disable")
        assert sum(o["active"] for o in sway("-t", "get_outputs")) == count
        for number in cycle:
            key(24, ALT | SHIFT)  # O
            target = f"HEADLESS-{number}"
            wait_for(lambda: workspace()["num"] == 1 and workspace()["output"] == target)
            wait_for(lambda: {name: w["id"] for name, w in windows(target).items() if w["visible"]} == ids)


with ExitStack() as stack:
    server = child("sway", "-c", root / "sway.conf", env=os.environ | {
        "WLR_BACKENDS": "headless", "WLR_HEADLESS_OUTPUTS": "3", "WLR_RENDERER": "pixman",
    })
    socket = runtime / f"sway-ipc.{os.getuid()}.{server.pid}.sock"
    wait_for(lambda: socket.is_socket())
    os.environ["SWAYSOCK"] = str(socket)
    display, = (p for p in runtime.glob("wayland-*") if p.is_socket())
    os.environ["WAYLAND_DISPLAY"] = str(display)
    seat = child("virtual-seat", text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    assert seat.stdout.readline() == "ready\n"
    check_shortcuts()
    check_hardware()
    check_windows()
    check_workspaces()
