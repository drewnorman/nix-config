"""Run inside the Mako check's private bus, with a fake user manager and logind."""

import atexit
import importlib.util
import itertools
import os
from pathlib import Path
import select
import socket
import subprocess
import sys
import time
from unittest.mock import patch

from gi.repository import Gio, GLib

root = Path(os.environ["XDG_RUNTIME_DIR"])
assert root == Path(os.environ["TMPDIR"]) / "runtime"
assert os.environ["DBUS_SYSTEM_BUS_ADDRESS"] == os.environ["DBUS_SESSION_BUS_ADDRESS"]
spec = importlib.util.spec_from_file_location("presentation", sys.argv[1])
p = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)
manual = "do-not-disturb"
states = {p.GAMMA: "active", "sway-session.target": "active"}


def systemctl(command, *args):
    unit = args[-1]
    if command == "show":
        return f"Job=\nActiveState={states[unit]}"
    assert unit == p.GAMMA and command in ("start", "stop")
    states[unit] = "active" if command == "start" else "inactive"
    return ""


p.systemctl = systemctl
if sys.argv[2] == "run":
    p.main("run")
    sys.exit(0)


def modes():
    return set(subprocess.check_output(["makoctl", "mode"], text=True).splitlines())


def wait_for(check):
    end = time.monotonic() + 4
    while not check():
        if time.monotonic() >= end:
            raise TimeoutError(check)
        GLib.MainContext.default().iteration(False)
        time.sleep(0.01)


# No session manager or desktop daemon should be auto-started by a failed attempt.
try:
    p.enter()
except GLib.Error:
    p.restore()
    assert not p.SUPPRESS.exists() and states[p.GAMMA] == "active"
else:
    raise AssertionError("Unexpected Mako before start")


def start_mako():
    daemon = subprocess.Popen(["mako", "-c", sys.argv[2]])
    atexit.register(daemon.terminate)
    wait_for(
        lambda: (
            Gio.bus_get_sync(Gio.BusType.SESSION)
            .call_sync(
                "org.freedesktop.DBus",
                "/org/freedesktop/DBus",
                "org.freedesktop.DBus",
                "NameHasOwner",
                GLib.Variant("(s)", (p.MAKO,)),
                None,
                Gio.DBusCallFlags.NONE,
                1000,
                None,
            )
            .unpack()[0]
        )
    )
    return daemon


daemon = start_mako()
p.set_mode("unrelated", True)
for dnd, awake, gamma in itertools.product((False, True), repeat=3):
    states["drew-ags-keep-awake.service"] = "active" if awake else "inactive"
    states[p.GAMMA] = "active" if gamma else "inactive"
    original = states.copy()
    p.set_mode(manual, dnd)
    p.enter()
    assert p.RESTORE.exists() == gamma and states[p.GAMMA] == "inactive"
    assert p.MODE in modes() and (manual in modes()) == dnd
    p.set_mode(manual, not dnd)
    p.restore()
    p.restore()
    assert states == original and not p.RESTORE.exists() and not p.SUPPRESS.exists()
    assert modes() == {"default", "unrelated"} | ({manual} if not dnd else set())

# A failed transition releases its fd and removes only presentation suppression.
with (
    patch.object(p, "inhibit", return_value=open(os.devnull, "rb")),
    patch.object(p, "monitor", side_effect=RuntimeError("failed setup")),
):
    try:
        p.main("run")
    except RuntimeError as exc:
        assert str(exc) == "failed setup"
    else:
        raise AssertionError("Expected startup failure")
assert states[p.GAMMA] == "active" and p.MODE not in modes()

# Failed restoration retains the obligation. Logout never starts a service.
p.enter()
states[p.GAMMA] = "activating"
try:
    p.restore()
except RuntimeError:
    assert p.RESTORE.exists() and p.MODE in modes()
else:
    raise AssertionError("Expected recovery to be required")
states[p.GAMMA] = "failed"
p.restore()
assert states[p.GAMMA] == "active"
p.enter()
states["sway-session.target"] = "deactivating"
p.restore()
assert states[p.GAMMA] == "inactive" and not p.RESTORE.exists()

# Send a real Unix fd via the private bus. EOF proves the child released it.
reader, writer = os.pipe()


def inhibit(_bus, _sender, _path, _iface, _method, args, invocation):
    assert args.unpack()[::3] == ("idle:sleep", "block")
    fds = Gio.UnixFDList.new()
    index = fds.append(writer)
    os.close(writer)
    invocation.return_value_with_unix_fd_list(GLib.Variant("(h)", (index,)), fds)


bus = Gio.bus_get_sync(Gio.BusType.SESSION)
api = Gio.DBusNodeInfo.new_for_xml("""
<node><interface name="org.freedesktop.login1.Manager">
<method name="Inhibit"><arg type="s"/><arg type="s"/><arg type="s"/><arg type="s"/>
<arg type="h" direction="out"/></method></interface></node>
""")
bus.register_object("/org/freedesktop/login1", api.interfaces[0], inhibit, None, None)
bus.call_sync(
    "org.freedesktop.DBus",
    "/org/freedesktop/DBus",
    "org.freedesktop.DBus",
    "RequestName",
    GLib.Variant("(su)", ("org.freedesktop.login1", 4)),
    None,
    Gio.DBusCallFlags.NONE,
    1000,
    None,
)
with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as ready:
    ready.bind(os.environ["NOTIFY_SOCKET"])
    child = subprocess.Popen([sys.executable, "-I", __file__, sys.argv[1], "run"])
    try:
        wait_for(lambda: select.select([ready], [], [], 0)[0] or child.poll() is not None)
        assert child.poll() is None and ready.recv(100) == b"READY=1"
        assert not select.select([reader], [], [], 0)[0] and p.RESTORE.exists()
        assert p.MODE in modes()
        try:
            p.main("recover")
        except BlockingIOError:
            pass
        else:
            raise AssertionError("Recovery must not dismantle a running presentation")
        p.set_mode(p.MODE, False)
        wait_for(lambda: p.MODE in modes())
        daemon.terminate()
        daemon.wait(timeout=3)
        daemon = start_mako()
        wait_for(lambda: p.MODE in modes())
        assert modes() == {"default", p.MODE}
    finally:
        child.terminate()
        assert child.wait(timeout=5) == 0
    assert select.select([reader], [], [], 1)[0] and not os.read(reader, 1)
    os.close(reader)
assert modes() == {"default"} and not p.RESTORE.exists()
print("Presentation ownership, rollback, readiness, mode recovery and inhibitor release passed")
