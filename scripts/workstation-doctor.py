"""Read-only diagnostics for x1c-g9. Run from the repository root."""

import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path


def command(*args, report_codes=()):
    result = subprocess.run(
        args,
        check=False,
        capture_output=True,
        text=True,
        errors="replace",
        timeout=30,
        env={**os.environ, "LC_ALL": "C", "SYSTEMD_COLORS": "0"},
    )
    if result.returncode and not (result.returncode in report_codes and result.stdout.strip()):
        raise ValueError(result.stderr.strip().split("\n")[-1] or f"{args[0]} exited {result.returncode}")
    return result.stdout.strip()


def read(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return "?"


def generations():
    booted, active = (Path("/run", f"{name}-system").resolve(strict=True) for name in ("booted", "current"))
    numbers = {p.resolve(): p.name.split("-")[1] for p in Path("/nix/var/nix/profiles").glob("system-*-link")}
    old, new = (numbers.get(p, p.name[:10]) for p in (booted, active))
    print(f"booted {old}, active {new} ({'same' if booted == active else 'different'})")
    print(f"  running {os.uname().release}, {boot_changes(booted, active)}")


def boot_changes(booted, active):
    def changed(name):
        return (booted / name).resolve(strict=True) != (active / name).resolve(strict=True)

    kernel = "reboot to load the active kernel" if changed("kernel") else "kernel unchanged"
    return kernel + (", initrd changed for next boot" if changed("initrd") else ", initrd unchanged")


TIMERS = ("fstrim.timer", "btrfs-scrub@-.timer")
CONTAINERS = ("podman.socket", "podman.service", "traefik-routes.service", "traefik-local-proxy.service")


def service_report(units, user, timer_wants=()):
    # Only check units expected to stay up. Ignore inactive oneshots, API
    # services behind sockets, optional daemons and transient inhibitors.
    if user:
        expected = ["podman.socket", "traefik-routes.service", "traefik-local-proxy.service"]
        if units.get("sway-session.target") == "active":
            expected += [
                "ags.service",
                "mako.service",
                "wireplumber.service",
                "pipewire.socket",
                "pipewire-pulse.socket",
            ]
    else:
        expected = [
            "tlp.service",
            "bluetooth.service",
            "iwd.service",
            "systemd-networkd.service",
            "systemd-resolved.service",
        ]
        expected.extend(name for name in TIMERS if name in timer_wants)
    failed = sorted(name for name, state in units.items() if state == "failed")
    absent = [
        f"{name} ({units.get(name, 'not loaded')})"
        for name in expected
        if units.get(name) not in ("active", "activating", "reloading", "failed")
    ]
    return f"failed {', '.join(failed) or 'none'} · unexpectedly down {', '.join(absent) or 'none'}"


def services(user=False):
    scope = "--user" if user else "--system"
    records = command("systemctl", scope, "list-units", "--all", "--output=json", "--no-pager")
    units = {row["unit"]: row["active"] for row in json.loads(records)}
    # NixOS can enable timers through either symlinks or target drop-ins.
    timer_wants = (
        [] if user else command("systemctl", "show", "timers.target", "-p", "Wants", "--value").split()
    )
    print(service_report(units, user, timer_wants))
    names = CONTAINERS if user else TIMERS
    print("  " + " · ".join(f"{name} {units.get(name, 'not loaded')}" for name in names))


def btrfs():
    # sysfs exposes device counters without CAP_SYS_ADMIN. Never reset them.
    stats = list(Path("/sys/fs/btrfs").glob("*/devinfo/*/error_stats"))
    if not stats:
        print("device counters unavailable")
    for path in stats:
        counters = [line.split() for line in path.read_text().splitlines()]
        errors = [f"{key}={value}" for key, value in counters if int(value)]
        print(f"{path.parents[2].name[:8]} device {path.parent.name} · {', '.join(errors) or 'zero errors'}")
    status = command("btrfs", "scrub", "status", "/")
    print(
        "  scrub / · "
        + ("no recorded stats" if "no stats available" in status else status.replace("\n", "\n    "))
    )


def resources():
    disk = shutil.disk_usage("/")
    print(
        f"{disk.free / 2**30:.1f} of {disk.total / 2**30:.1f} GiB free on / (shared with /nix and /persist)"
    )
    mem = dict(
        re.findall(r"^(MemAvailable|MemTotal):\s+(\d+)", Path("/proc/meminfo").read_text(), re.MULTILINE)
    )
    print(f"  RAM {int(mem['MemAvailable']) / 2**20:.1f} of {int(mem['MemTotal']) / 2**20:.1f} GiB available")
    swaps = command("swapon", "--show=NAME,SIZE,USED,PRIO")
    print("  swap · " + (swaps.replace("\n", "\n         ") or "none"))


def power():
    battery = Path("/sys/class/power_supply/BAT0")
    full, design = (read(battery / key) for key in ("energy_full", "energy_full_design"))
    health = f"{int(full) / int(design):.1%}" if full.isdigit() and design.isdigit() and int(design) else "?"
    source = {"0": "battery", "1": "AC"}.get(read("/sys/class/power_supply/AC/online"), "?")
    print(
        f"{source} · {read(battery / 'capacity')}% ({read(battery / 'status')}) · full/design {health}"
        f" · {read(battery / 'cycle_count')} cycles · ceiling {read(battery / 'charge_control_end_threshold')}%"
    )
    cpu = Path("/sys/devices/system/cpu")
    boost = {"0": "on", "1": "off"}.get(read(cpu / "intel_pstate/no_turbo"), "?")
    print(
        f"  firmware {read('/sys/firmware/acpi/platform_profile')} · boost {boost}"
        f" · EPP {read(cpu / 'cpu0/cpufreq/energy_performance_preference')}"
    )


def thermals():
    def temperature(paths):
        value = next((read(p) for p in paths), "?")
        return f"{int(value) / 1000:.1f}°C" if value.isdigit() else "?"

    devices = Path("/sys/class")
    cpu = temperature(
        z / "temp" for z in (devices / "thermal").glob("thermal_zone*") if read(z / "type") == "x86_pkg_temp"
    )
    nvme = temperature(devices.glob("nvme/nvme0/hwmon*/temp1_input"))
    fans = [
        read(p) for p in sorted(devices.glob("hwmon/*/fan*_input")) if read(p.parent / "name") == "thinkpad"
    ]
    print(f"CPU package {cpu} · NVMe {nvme} · fans {', '.join(fans) or '?'} RPM")


def inhibitors():
    data = command(
        "busctl",
        "--system",
        "--auto-start=no",
        "--json=short",
        "call",
        "org.freedesktop.login1",
        "/org/freedesktop/login1",
        "org.freedesktop.login1.Manager",
        "ListInhibitors",
    )
    entries = json.loads(data)["data"][0]
    print(
        " · ".join(f"{who} ({mode})" for what, who, _, mode, *_ in entries if "sleep" in what.split(":"))
        or "none"
    )


def warnings():
    log = command(
        "journalctl", "-k", "-b", "--since=-24h", "-p", "warning", "-o", "short-monotonic", "--no-pager"
    )
    if not log or log == "-- No entries --":
        print("no visible kernel warnings (journal access may be limited)")
        return
    pattern = r"usb[- ]?c|type[- ]?c|ucsi|usb4|thunderbolt|dock|\bdrm\b|i915|displayport|hdmi|edid|\bmst\b"
    matches = [line for line in log.splitlines() if re.search(pattern, line, re.IGNORECASE)]
    print("\n  ".join(matches[-5:]) or "none in visible journal")


def main():
    counter = Path("/sys/devices/system/cpu/cpu0/thermal_throttle/package_throttle_total_time_ms")
    before, start = read(counter), time.monotonic()
    for label, check in (
        ("System", generations),
        ("System units", services),
        ("User units", lambda: services(True)),
        ("Storage", resources),
        ("Btrfs", btrfs),
        ("Power", power),
        ("Thermals", thermals),
        ("Sleep inhibitors", inhibitors),
        ("USB-C/display warnings (boot, last 24h)", warnings),
        (
            "Persistence",
            lambda: print(
                command(sys.executable, "scripts/persistence-audit.py", "--summary", report_codes=(1, 2))
            ),
        ),
    ):
        print(f"{label} · ", end="", flush=True)
        try:
            check()
        except (OSError, ValueError, KeyError, IndexError, subprocess.TimeoutExpired) as error:
            print(f"unavailable ({error})")
    after = read(counter)
    count = read(counter.with_name("package_throttle_count"))
    delta = (
        f"+{int(after) - int(before)} ms in {time.monotonic() - start:.1f}s"
        if after.isdigit() and before.isdigit()
        else "?"
    )
    print(f"Package throttling · {delta} ({after} ms, {count} events since boot)")


if __name__ == "__main__":
    main()
