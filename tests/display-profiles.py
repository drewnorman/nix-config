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
    "/dev/stdin", input=json.dumps({"center": "TEST-C", "right": "TEST-R"})) + "\n")
run("sops-install-secrets", "-ignore-passwd", "manifest.json")
rendered = runtime / "secrets/rendered"
for path in ("display-ids.conf", "display-profiles.conf"):
    assert (rendered / path).stat().st_mode & 0o777 == 0o400
    assert "<SOPS:" not in (rendered / path).read_text()


def private(name):
    return Path(name).read_text().replace("/run/secrets/rendered", str(rendered))


Path("kanshi.conf").write_text(private("kanshi.in"))
backgrounds = private("backgrounds")
panorama = Path(backgrounds.splitlines()[0].split()[-1].replace("$HOME", str(Path.home())))
panorama.mkdir(parents=True)
for output in ("eDP-1", "HDMI-A-1", "DP-2"):
    (panorama / f"{output}.jpg").touch()

# The headless backend advertises just its current mode. Seed the physical sizes.
config = f"""output * mode 1920x1080
output eDP-1 mode 1920x1200
swaybg_command {root}/record-wallpaper
""" + private("layout") + backgrounds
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


C, R = "TEST-C", "TEST-R"
for heads, name, serials in [("L", "mobile", []), ("CL", "hdmi", [C]), ("RL", "displayport", [R])]:
    with ExitStack() as stack:
        start(heads, len(heads))
        profile(name, serials)

with ExitStack() as stack:
    daemon = start("LCRCRX", 3)
    profile("desk", [C, R])
    sway("output HEADLESS-2 unplug")
    profile("displayport", [R])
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
    sway("create_output")
    profile("hdmi", [C])
    sway("create_output")
    profile("desk", [C, R])
    sway("create_output")
    wait(lambda: len(sway("-t", "get_outputs")) == 4)
    wait(lambda: run("kanshictl", "status", env=env) == "Current profile: (none)")
    assert all(o["active"] for o in sway("-t", "get_outputs"))
    sway("output HEADLESS-6 unplug")
    profile("desk", [C, R])
    assert daemon.poll() is None

log = Path("kanshi.log").read_text()
assert "no profile matched" in log and "[monitor]" in log
assert C not in log and R not in log
