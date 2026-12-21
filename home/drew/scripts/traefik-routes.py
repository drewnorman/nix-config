"""Publish only opted-in local HTTP routes to Traefik's watched directory."""

from collections import Counter
import ipaddress
import json
import os
from pathlib import Path
import re
import select
import signal
import subprocess
import sys
import time


# Reject unsupported labels as a group. In particular, never publish a
# route after silently dropping its authentication middleware or TLS.
SUPPORTED = re.compile(
    r"traefik\.(enable|docker\.network|http\.routers\.[\w-]+\.(rule|entrypoints|service)"
    r"|http\.services\.[\w-]+\.loadbalancer\.server\.port)"
)


def routes(containers):
    candidates = []
    for labels, networks in containers:
        if labels.get("traefik.enable") != "true":
            continue
        if labels.get("traefik.docker.network", "local-proxy") != "local-proxy":
            continue
        if any(k.lower().startswith("traefik.") and not SUPPORTED.fullmatch(k) for k in labels):
            print("Skipping unsupported Traefik labels", file=sys.stderr)
            continue
        address = ((networks or {}).get("local-proxy") or {}).get("IPAddress")
        if not address:
            continue
        ip = ipaddress.IPv4Address(address)
        for key, rule in labels.items():
            match = re.fullmatch(r"traefik\.http\.routers\.([\w-]+)\.rule", key)
            if not match or not all(
                re.fullmatch(r"Host\(`[a-zA-Z0-9_.-]+`\)", host.strip()) for host in rule.split("||")
            ):
                continue
            name = match[1]
            prefix = f"traefik.http.routers.{name}"
            service = labels.get(f"{prefix}.service", name)
            port = labels.get(f"traefik.http.services.{service}.loadbalancer.server.port", "")
            if (
                labels.get(f"{prefix}.entrypoints", "web") != "web"
                or not re.fullmatch(r"[\w-]+", service)
                or not re.fullmatch(r"[0-9]{1,5}", port)
                or not 0 < int(port) <= 65535
            ):
                continue
            candidates.append((name, rule, service, f"http://{ip}:{int(port)}"))

    # Project names are global. Never let the order of podman ps silently
    # redirect an existing router to a different project's service.
    names = Counter(row[0] for row in candidates)
    targets = Counter(row[2] for row in candidates)
    routers, services = {}, {}
    for name, rule, service, url in candidates:
        if names[name] != 1 or targets[service] != 1:
            print("Skipping conflicting Traefik router or service", file=sys.stderr)
            continue
        routers[name] = {"rule": rule, "entryPoints": ["web"], "service": service}
        services[service] = {"loadBalancer": {"servers": [{"url": url}]}}
    return {"http": {"routers": routers, "services": services}}


def podman(*args):
    return subprocess.check_output(["podman", *args], text=True, timeout=15, stderr=subprocess.DEVNULL)


def discover():
    # Keep environment, commands and unrelated metadata out of the route file.
    ids = podman("ps", "--filter", "label=traefik.enable=true", "--format", "{{.ID}}", "--no-trunc").split()
    if not ids:
        return []
    template = (
        '[{{json .Config.Labels}},{{json .NetworkSettings.Networks}},'
        '{{json .State.Status}},{{if .State.Health}}{{json .State.Health.Status}}{{else}}""{{end}}]'
    )
    rows = podman("container", "inspect", "--format", template, *ids)
    return [
        (labels, networks)
        for labels, networks, status, health in map(json.loads, rows.splitlines())
        if status == "running" and health in ("", "healthy")
    ]


def publish(directory, config):
    # JSON is valid YAML. Replace within the watched directory so the bind
    # mount stays valid across updates and readers never see a partial file.
    target = directory / "routes.yaml"
    if not config["http"]["routers"]:
        # Empty router maps are invalid for the file provider. Removing
        # the file withdraws the last route without leaving stale targets.
        target.unlink(missing_ok=True)
        return
    data = json.dumps(config, sort_keys=True)
    if not target.exists() or target.read_text() != data:
        temp = directory / ".routes.tmp"
        temp.write_text(data)
        temp.replace(target)


def main():
    directory = Path(os.environ["RUNTIME_DIRECTORY"])
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    # Subscribe before discovery. Reconcile periodically in case an event
    # was missed, and batch bursts from compose up/down.
    events = subprocess.Popen(
        ["podman", "events", "--since", "5s", "--format", "{{.Type}}"], stdout=subprocess.PIPE
    )
    try:
        while True:
            publish(directory, routes(discover()))
            if select.select([events.stdout], [], [], 60)[0]:
                time.sleep(0.2)
                if not os.read(events.stdout.fileno(), 65536):
                    sys.exit("Podman event stream closed")
    finally:
        publish(directory, routes([]))
        events.terminate()


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        sys.exit(f"Podman route discovery failed ({type(error).__name__})")
