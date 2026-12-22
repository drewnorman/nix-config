"""Explicit Sway presentation session and serialized Mako mode changes."""

from contextlib import contextmanager
import fcntl
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys

from gi.repository import Gio, GLib, GLibUnix

UNIT = "drew-presentation.service"
GAMMA = "gammastep.service"
MAKO = "org.freedesktop.Notifications"
INTERFACE = "fr.emersion.Mako"
MODE = "drew-presentation"
RUNTIME = Path(os.environ["XDG_RUNTIME_DIR"])
STATE = RUNTIME / MODE
RESTORE = STATE / "restore-gammastep"
SUPPRESS = STATE / "suppress"


def systemctl(*args, timeout=8):
    return subprocess.check_output(
        ["systemctl", "--user", "--job-mode=fail", *args], text=True, timeout=timeout
    ).strip()


def unit_state(unit):
    properties = systemctl("show", "--all", "-p", "ActiveState", "-p", "Job", unit)
    info = dict(line.split("=", 1) for line in properties.splitlines())
    return "changing" if info["Job"] else info["ActiveState"]


def set_mode(mode, enable):
    # Both the manual toggle and the coordinator replace Mako's complete mode list.
    with (RUNTIME / "drew-mako-modes.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        bus = Gio.bus_get_sync(Gio.BusType.SESSION)

        def call(method, params=None):
            return bus.call_sync(
                MAKO,
                "/fr/emersion/Mako",
                INTERFACE,
                method,
                params,
                None,
                Gio.DBusCallFlags.NO_AUTO_START,
                2500,
                None,
            ).unpack()

        (modes,) = call("ListModes")
        if (mode in modes) == enable:
            return
        updated = [*modes, mode] if enable else [m for m in modes if m != mode]
        call("SetModes", GLib.Variant("(as)", (updated,)))
        (confirmed,) = call("ListModes")
        if (mode in confirmed) != enable:
            raise RuntimeError("Mako mode change not confirmed")


@contextmanager
def inhibit():
    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
    reply, fds = bus.call_with_unix_fd_list_sync(
        "org.freedesktop.login1",
        "/org/freedesktop/login1",
        "org.freedesktop.login1.Manager",
        "Inhibit",
        GLib.Variant("(ssss)", ("idle:sleep", "Drew presentation", "Presentation in progress", "block")),
        GLib.VariantType.new("(h)"),
        Gio.DBusCallFlags.NO_AUTO_START,
        3000,
        None,
        None,
    )
    # Own the inhibitor until restoration is complete, even on a failed start.
    fd = fds.steal_fds()[reply.unpack()[0]]
    try:
        yield
    finally:
        os.close(fd)


def enter():
    if RESTORE.exists() or SUPPRESS.exists():
        raise RuntimeError("Previous presentation needs recovery")
    gamma = unit_state(GAMMA)
    if gamma not in ("active", "inactive"):
        raise RuntimeError("Cannot establish Gammastep state")
    # Write obligations first so ExecStopPost can unwind an interrupted start.
    STATE.mkdir(mode=0o700, exist_ok=True)
    SUPPRESS.touch()
    set_mode(MODE, True)
    if gamma == "active":
        RESTORE.touch()
        systemctl("stop", GAMMA)
    if unit_state(GAMMA) != "inactive":
        raise RuntimeError("Gammastep is not stopped")


def restore(recover=False):
    # Sway queues its own stop job before PartOf units are stopped. Starting
    # Gammastep in that transaction could resurrect the graphical session.
    if RESTORE.exists():
        if unit_state("sway-session.target") == "active":
            if unit_state(GAMMA) in ("inactive", "failed"):
                systemctl("start", GAMMA)
            if unit_state(GAMMA) != "active":
                raise RuntimeError("Gammastep needs recovery")
        RESTORE.unlink()
    if SUPPRESS.exists() or recover:
        try:
            set_mode(MODE, False)
        except GLib.Error as error:
            # Mako's in-memory modes disappear with the daemon.
            if not any(
                error.matches(Gio.dbus_error_quark(), code)
                for code in (Gio.DBusError.SERVICE_UNKNOWN, Gio.DBusError.NAME_HAS_NO_OWNER)
            ):
                raise
        SUPPRESS.unlink(missing_ok=True)


def monitor():
    loop = GLib.MainLoop()
    bus = Gio.bus_get_sync(Gio.BusType.SESSION)

    def reconcile(*_):
        # A replacement Mako starts with its default modes. Only reassert our own.
        try:
            set_mode(MODE, True)
        except (GLib.Error, RuntimeError) as error:
            print(f"Presentation suppression incomplete: {error}", file=sys.stderr)

    def changed(_bus, _sender, _path, _interface, _signal, params):
        _, values, invalidated = params.unpack()
        if "Modes" in values or "Modes" in invalidated:
            reconcile()

    Gio.bus_watch_name_on_connection(bus, MAKO, Gio.BusNameWatcherFlags.NONE, reconcile, None)
    bus.signal_subscribe(
        MAKO,
        "org.freedesktop.DBus.Properties",
        "PropertiesChanged",
        "/fr/emersion/Mako",
        INTERFACE,
        Gio.DBusSignalFlags.NONE,
        changed,
    )
    GLibUnix.signal_add(GLib.PRIORITY_HIGH, signal.SIGTERM, lambda *_: loop.quit())
    # Gammastep may take time to stop. Recheck suppression before reporting ready.
    set_mode(MODE, True)
    address = os.environ["NOTIFY_SOCKET"]
    with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as notify:
        notify.sendto(b"READY=1", "\0" + address[1:] if address.startswith("@") else address)
    loop.run()


def main(action):
    if action in ("dnd-on", "dnd-off"):
        set_mode("do-not-disturb", action == "dnd-on")
        return
    if action in ("start", "stop"):
        systemctl(action, UNIT, timeout=55)
        return

    # Held for the entire presentation, including rollback. The ordinary
    # Gammastep toggle uses this same lock. No other idle inhibitor is touched.
    with (RUNTIME / "drew-presentation.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if action == "run":
            if not os.environ.get("NOTIFY_SOCKET"):
                raise RuntimeError("Start presentation mode through the user service")
            with inhibit():
                try:
                    enter()
                    monitor()
                finally:
                    restore()
        elif action == "cleanup":
            restore()
        elif action == "recover":
            restore(recover=True)
            if unit_state(UNIT) == "failed":
                systemctl("reset-failed", UNIT)
        else:
            raise ValueError("Unknown presentation action")


if __name__ == "__main__":
    main(sys.argv[1])
