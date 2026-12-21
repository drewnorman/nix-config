{ pkgs, drew }:

let
  files = drew.xdg.configFile;
  network = files."containers/systemd/local-proxy.network";
  discovery = files."systemd/user/traefik-routes.service";
  proxy = files."containers/systemd/traefik-local-proxy.container";
in
assert !pkgs.lib.hasInfix ".sock" proxy.text;
assert !pkgs.lib.hasInfix "providers.docker" proxy.text;
pkgs.testers.runNixOSTest {
  name = "traefik-routes";
  nodes.machine = {
    virtualisation = {
      podman.enable = true;
      memorySize = 2048;
      diskSize = 4096;
    };
    networking.useDHCP = false;
    boot.kernel.sysctl."net.ipv4.ip_unprivileged_port_start" = 80;
    users.users.alice = {
      isNormalUser = true;
      uid = 1000;
      linger = true;
    };
  };

  testScript = ''
    import json
    import runpy
    import shlex

    routes = runpy.run_path("${../home/drew/scripts/traefik-routes.py}")["routes"]
    labels = {
        "traefik.enable": "true",
        "traefik.http.routers.site.rule": "Host(`site.localhost`)",
        "traefik.http.routers.site.service": "astro",
        "traefik.http.services.astro.loadbalancer.server.port": "4321",
    }
    networks = {"local-proxy": {"IPAddress": "10.89.0.4"}}
    site = (labels, networks)
    assert routes([site])["http"]["routers"]["site"]["service"] == "astro"
    assert not routes([site, site])["http"]["routers"]
    for key, value in [
        ("traefik.http.routers.site.middlewares", "auth"),
        ("traefik.http.routers.site.rule", "Host(`site.localhost`) || PathPrefix(`/`)"),
        ("traefik.http.services.astro.loadbalancer.server.port", "0"),
        ("traefik.docker.network", "other"),
    ]:
        assert not routes([(labels | {key: value}, networks)])["http"]["routers"]

    def user(command):
        return "su - alice -c " + shlex.quote("export XDG_RUNTIME_DIR=/run/user/1000; " + command)

    machine.wait_for_unit("user@1000.service")
    machine.succeed("systemctl start network-online.target")
    # Use the real generated units with an offline image containing the
    # pinned static Traefik binary. No registry access or host containers.
    machine.succeed(user(
        "set -e; mkdir -p .config/{containers/systemd,systemd/user}; "
        "cp ${network.source} .config/containers/systemd/local-proxy.network; "
        "cp ${proxy.source} .config/containers/systemd/traefik-local-proxy.container; "
        "cp ${discovery.source} .config/systemd/user/traefik-routes.service; "
        "tar -C ${pkgs.traefik}/bin -cf - traefik | podman import --change 'ENTRYPOINT [\"/traefik\"]' - docker.io/library/traefik:v3.7; "
        "tar -cf - --files-from /dev/null | podman import - localhost/backend; "
        "systemctl --user daemon-reload; systemctl --user start traefik-local-proxy.service"
    ))
    machine.succeed(user("systemctl --user is-active traefik-routes.service"))
    machine.succeed("test -S /run/user/1000/podman/podman.sock")
    pid = int(machine.succeed(user("podman inspect --format '{{.State.Pid}}' traefik-local-proxy")))
    machine.succeed(f"test -d /proc/{pid}/root/routes")
    for path in ("run/docker.sock", "var/run/docker.sock", "run/user/1000/podman/podman.sock"):
        machine.succeed(f"test ! -e /proc/{pid}/root/{path}")
    mounts = machine.succeed(user("podman inspect --format '{{json .Mounts}}' traefik-local-proxy"))
    mount, = json.loads(mounts)
    assert mount["Source"] == "/run/user/1000/traefik-routes"
    assert mount["Destination"] == "/routes" and not mount["RW"]
    assert machine.succeed(user("podman port traefik-local-proxy 80")).strip() == "127.0.0.1:80"

    def backend(name, enabled="true", network="local-proxy"):
        return user(
            f"podman run -d --name {name} --network {network} "
            f"--label traefik.enable={enabled} --label traefik.docker.network=local-proxy "
            f"--label 'traefik.http.routers.{name}.rule=Host(`{name}.localhost`) || Host(`alias.{name}.localhost`)' "
            f"--label traefik.http.routers.{name}.entrypoints=web "
            f"--label traefik.http.services.{name}.loadbalancer.server.port=8025 "
            "--label private.test=private-marker --env TEST=private-marker "
            "-v /nix/store:/nix/store:ro localhost/backend ${pkgs.python3}/bin/python -m http.server 8025 "
            "--directory ${pkgs.writeTextDir "index.html" "routed"}"
        )

    def request(name):
        return f"curl -sS --max-time 3 -H 'Host: {name}.localhost' http://127.0.0.1/"

    def missing(name):
        return request(name) + " -o /dev/null -w '%{http_code}' | grep -x 404"

    machine.succeed(backend("wordpress"), backend("hidden", "false"), backend("outside", network="podman"))
    machine.wait_until_succeeds(request("wordpress") + " | grep routed", timeout=30)
    machine.succeed(request("alias.wordpress") + " | grep routed", missing("hidden"), missing("outside"))
    published = machine.succeed("cat /run/user/1000/traefik-routes/routes.yaml")
    assert "private-marker" not in published
    assert list(json.loads(published)["http"]["routers"]) == ["wordpress"]
    machine.succeed(user("podman stop -t 1 wordpress"))
    machine.wait_until_succeeds(missing("wordpress"), timeout=20)
    machine.succeed(user("podman start wordpress"))
    machine.wait_until_succeeds(request("wordpress") + " | grep routed", timeout=20)
    machine.succeed(user("systemctl --user restart traefik-routes.service"))
    machine.succeed(backend("mailpit"))
    machine.wait_until_succeeds(request("mailpit") + " | grep routed", timeout=20)
  '';
}
