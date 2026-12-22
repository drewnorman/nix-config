"""Real Kanshi and Sway, synthetic monitor identities and a disposable age key."""

from contextlib import ExitStack
import json
import os
from pathlib import Path
import subprocess as sp
import time

root = Path.cwd()
runtime = root / "runtime"
assert Path.home() == root / "home" and Path(os.environ["XDG_RUNTIME_DIR"]) == runtime
assert not any(runtime.iterdir()) and not any(Path.home().iterdir())
assert not {"WAYLAND_DISPLAY", "WAYLAND_SOCKET", "SWAYSOCK", "DISPLAY"} & os.environ.keys()
os.environ["DBUS_SYSTEM_BUS_ADDRESS"] = os.environ["DBUS_SESSION_BUS_ADDRESS"]


def run(*args, **kwargs):
    return sp.check_output(args, timeout=5, text=True, **kwargs).strip()


def wait(check):
    for _ in range(120):
        if check():
            return
        time.sleep(0.025)
    if Path("kanshi.log").exists():
        print(Path("kanshi.log").read_text(errors="replace")[-1200:])
    raise AssertionError(f"Timeout at line {check.__code__.co_firstlineno}")


def child(*args, stderr=None, **kwargs):
    process = sp.Popen(args, env=env | kwargs, stderr=stderr)
    stack.callback(process.wait, timeout=3)
    stack.callback(process.terminate)
    return process


def sway(*args):
    return json.loads(run("swaymsg", "-r", *args, env=env))


def profile(name, serials):
    def matches():
        result = sp.run(["kanshictl", "status"], env=env, capture_output=True, text=True, timeout=2)
        return result.stdout.splitlines()[:1] == [f"Current profile: {name}"]

    wait(matches)
    outputs = sorted(sway("-t", "get_outputs"), key=lambda o: o["rect"]["x"])
    assert len(outputs) == len(serials) + 1
    assert outputs[0]["name"] == "eDP-1"
    assert [o["serial"] for o in outputs[1:]] == list(serials)
    for i, output in enumerate(outputs):
        assert output["active"] and output["scale"] == 1
        assert output["rect"] == dict(x=i * 1920, y=0, width=1920, height=1080 if i else 1200)
    if "TEST-R" in serials:
        crop = "DP-2" if name == "desk" else "HDMI-A-1"
        wait(lambda: Path("wallpaper").exists() and
             f"LG Electronics LG FULL HD TEST-R -i {panorama}/{crop}.jpg" in Path("wallpaper").read_text())


run("age-keygen", "-o", "identity", stderr=sp.DEVNULL)
recipient = run("age-keygen", "-y", "identity")
Path("monitors.yaml").write_text(run(
    "sops", "encrypt", "--age", recipient, "--input-type", "json", "--output-type", "yaml",
    "/dev/stdin", input=json.dumps({
        "center": "TEST-C", "right": "TEST-R",
        "gammastep-latitude": "0.0", "gammastep-longitude": "0.0",
    })) + "\n")
run("sops-install-secrets", "-ignore-passwd", "manifest.json")
rendered = runtime / "secrets/rendered"
for path in ("display-ids.conf", "display-profiles.conf", "gammastep.ini"):
    assert (rendered / path).stat().st_mode & 0o777 == 0o400
    assert "<SOPS:" not in (rendered / path).read_text()


ini = rendered / "gammastep.ini"
assert {"lat=0.0", "lon=0.0", "location-provider=manual", "adjustment-method=wayland",
        "temp-day=5200", "temp-night=4400", "fade=1"} <= set(ini.read_text().splitlines())
run("gammastep", "-p", "-c", ini, stderr=sp.DEVNULL)


def private(name):
    return Path(name).read_text().replace("/run/secrets/rendered", str(rendered))


Path("kanshi.conf").write_text(private("kanshi.in"))
backgrounds = private("backgrounds")
panorama = Path(backgrounds.splitlines()[0].split()[-1].replace("$HOME", str(Path.home())))
panorama.mkdir(parents=True)
for output in ("eDP-1", "HDMI-A-1", "DP-2"):
    (panorama / f"{output}.jpg").touch()

# The headless backend advertises just its current mode. Seed the physical sizes.
base = f"""output * mode 1920x1080
output eDP-1 mode 1920x1200
swaybg_command {root}/record-wallpaper
"""
config = base + private("layout") + backgrounds
Path("sway.conf").write_text(config)


def start(heads, count):
    global env
    env = dict(os.environ)
    Path("wallpaper").unlink(missing_ok=True)
    server = child("sway", "-c", str(root / "sway.conf"), WLR_BACKENDS="headless",
                   WLR_HEADLESS_OUTPUTS=str(count), WLR_RENDERER="pixman",
                   TEST_HEADS=heads, LD_PRELOAD=str(root / "heads.so"))
    socket = runtime / f"sway-ipc.{os.getuid()}.{server.pid}.sock"
    wait(socket.is_socket)
    display, = (p for p in runtime.glob("wayland-*") if p.is_socket())
    env.update(SWAYSOCK=str(socket), WAYLAND_DISPLAY=display.name)
    wait(lambda: len(sway("-t", "get_outputs")) == count)
    log = stack.enter_context(open("kanshi.log", "a"))
    return child("./start-kanshi", "-c", str(root / "kanshi.conf"), stderr=log)


def workspace_outputs():
    return {w["num"]: w["output"] for w in sway("-t", "get_workspaces")}


def windows():
    found = {}

    def visit(node):
        if node.get("app_id"):
            found[node["app_id"]] = node
        for sub in node["nodes"] + node["floating_nodes"]:
            visit(sub)

    visit(sway("-t", "get_tree"))
    return found


def populate(number, command=None):
    sway(f"workspace number {number}")
    name = f"test-{number}"
    client = child("alacritty", "--class", name, "-e", "sleep", "45")
    wait(lambda: windows().get(name, {}).get("focused"))
    if command:
        sway(command)
    return client.pid, windows()[name]["id"]


def check_windows(original):
    now = windows()
    assert {k: (v["pid"], v["id"]) for k, v in now.items()} == original
    assert now["test-2"]["type"] == "floating_con"
    floating = now["test-2"]["rect"]
    bounds = next(w["rect"] for w in sway("-t", "get_workspaces") if w["num"] == 2)
    for axis, size in (("x", "width"), ("y", "height")):
        assert bounds[axis] <= floating[axis] + floating[size] / 2 < bounds[axis] + bounds[size]
    assert now["test-3"]["fullscreen_mode"] == 1
    assert not now["test-7"]["visible"]


C, R = "TEST-C", "TEST-R"
for heads, name, serials in [("L", "mobile", []), ("CL", "hdmi", [C]), ("RL", "displayport", [R])]:
    with ExitStack() as stack:
        start(heads, len(heads))
        profile(name, serials)

with ExitStack() as stack:
    daemon = start("LCRCRX", 3)
    profile("desk", [C, R])
    original = {
        "test-2": populate(2, "floating enable"),
        "test-3": populate(3, "fullscreen enable"),
        "test-7": populate(7, "move scratchpad"),
    }
    assert workspace_outputs()[2] == "HEADLESS-2" and workspace_outputs()[3] == "HEADLESS-3"
    sway("output HEADLESS-2 unplug")
    profile("displayport", [R])
    assert workspace_outputs()[2] == "eDP-1"
    check_windows(original)
    # Focus the other external before creating a workspace whose home is absent.
    sway("workspace number 3")
    original["test-8"] = populate(8)
    assert workspace_outputs()[8] == "eDP-1"
    # Force an observable change. A plain status query can report the old profile.
    sway("output HEADLESS-3 pos 3840 0")
    wait(lambda: any(o["rect"]["x"] == 3840 for o in sway("-t", "get_outputs")))
    Path("wallpaper").unlink(missing_ok=True)
    sway("reload")
    wait(lambda: Path("wallpaper").exists() and
         f"TEST-R -i {panorama}/HDMI-A-1.jpg" in Path("wallpaper").read_text())
    profile("displayport", [R])
    sway("output HEADLESS-3 unplug")
    profile("mobile", [])
    assert {workspace_outputs()[n] for n in (2, 3, 8)} == {"eDP-1"}
    check_windows(original)
    sway("create_output")
    profile("hdmi", [C])
    assert workspace_outputs()[2] == workspace_outputs()[8] == "HEADLESS-4"
    assert workspace_outputs()[3] == "eDP-1"
    sway("create_output")
    profile("desk", [C, R])
    assert workspace_outputs()[3] == "HEADLESS-5"
    check_windows(original)
    sway("create_output")
    wait(lambda: len(sway("-t", "get_outputs")) == 4)
    wait(lambda: run("kanshictl", "status", env=env) == "Current profile: (none)")
    assert all(o["active"] for o in sway("-t", "get_outputs"))
    sway("output HEADLESS-6 unplug")
    profile("desk", [C, R])
    assert daemon.poll() is None
    daemon.terminate()
    daemon.wait(timeout=3)
    sway("output eDP-1 disable")
    wait(lambda: any(o["name"] == "eDP-1" and not o["active"] for o in sway("-t", "get_outputs")))
    sway("output eDP-1 enable power on mode 1920x1200 position 0 0 scale 1")
    wait(lambda: any(o["name"] == "eDP-1" and o["active"] and o["power"]
                     and o["rect"] == dict(x=0, y=0, width=1920, height=1200)
                     for o in sway("-t", "get_outputs")))
    check_windows(original)

# Reverse both the initial enumeration and the order of reconnection.
with ExitStack() as stack:
    start("RCLRC", 3)
    profile("desk", [C, R])
    manual = populate(3)
    sway("move workspace to output right")
    assert workspace_outputs()[3] == "eDP-1"
    populate(6)
    populate(5)
    sway("output HEADLESS-1 unplug")
    profile("hdmi", [C])
    assert workspace_outputs()[3] == workspace_outputs()[6] == "eDP-1"
    assert workspace_outputs()[5] == "HEADLESS-2"
    sway("output HEADLESS-2 unplug")
    profile("mobile", [])
    sway("create_output")
    profile("displayport", [R])
    assert workspace_outputs()[6] == "HEADLESS-4"
    sway("create_output")
    profile("desk", [C, R])
    assert workspace_outputs()[5] == "HEADLESS-5" and workspace_outputs()[3] == "eDP-1"
    assert (windows()["test-3"]["pid"], windows()["test-3"]["id"]) == manual

# Model a session that was already running before the Sway assignment reload.
legacy = base + """
output eDP-1 pos 0 0
output HEADLESS-2 pos 1920 0
output HEADLESS-3 pos 3840 0
workspace 1 output eDP-1
workspace 2 output HEADLESS-2
workspace 3 output HEADLESS-3
workspace 5 output HEADLESS-2
"""
with ExitStack() as stack:
    Path("sway.conf").write_text(legacy)
    start("LCRCR", 3)
    old = populate(5)
    wait(lambda: run("kanshictl", "status", env=env) == "Current profile: desk")
    before = workspace_outputs()
    Path("sway.conf").write_text(config)
    offset = Path("kanshi.log").stat().st_size
    sway("reload")
    # Wait for exec_always to finish before initiating a separate unplug.
    wait(lambda: b"configuration for profile 'desk' applied" in Path("kanshi.log").read_bytes()[offset:])
    profile("desk", [C, R])
    assert workspace_outputs() == before
    assert windows()["test-5"]["focused"]
    sway("output HEADLESS-2 unplug")
    profile("displayport", [R])
    # A reload does not rewrite priorities cached by an existing workspace.
    assert workspace_outputs()[5] in {"HEADLESS-3", "eDP-1"}
    sway("create_output")
    profile("desk", [C, R])
    assert workspace_outputs()[5] == "HEADLESS-4"
    assert (windows()["test-5"]["pid"], windows()["test-5"]["id"]) == old

log = Path("kanshi.log").read_text()
assert "no profile matched" in log and "[monitor]" in log
assert C not in log and R not in log
