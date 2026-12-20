{ pkgs, ... }:

{
  systemd.user.sockets.podman = {
    Unit.Description = "Podman API socket";
    Socket = {
      ListenStream = "%t/podman/podman.sock";
      SocketMode = "0660";
    };
    Install.WantedBy = [ "sockets.target" ];
  };

  systemd.user.services.podman = {
    Unit.Description = "Podman API service";
    Service = {
      ExecStart = "${pkgs.podman}/bin/podman system service --time=0";
      Type = "exec";
    };
  };

  systemd.user.services.traefik-local-proxy-start = {
    Unit = {
      Description = "Start Traefik local development proxy";
      Wants = [ "podman.socket" ];
      After = [ "podman.socket" ];
    };
    Service = {
      Type = "oneshot";
      ExecStartPre = "${pkgs.systemd}/bin/systemctl --user daemon-reload";
      ExecStart = "${pkgs.systemd}/bin/systemctl --user start traefik-local-proxy.service";
    };
  };

  systemd.user.timers.traefik-local-proxy-start = {
    Unit.Description = "Start Traefik local development proxy after user manager startup";
    Timer = {
      OnStartupSec = "15s";
      Unit = "traefik-local-proxy-start.service";
    };
    Install.WantedBy = [ "timers.target" ];
  };

  xdg.configFile = {
    "containers/systemd/local-proxy.network".text = ''
      [Network]
      NetworkName=local-proxy
    '';
    "containers/systemd/traefik-local-proxy.container".text = ''
      [Unit]
      Description=Rootless Traefik local development proxy
      Requires=podman.socket local-proxy.network
      After=podman.socket local-proxy.network

      [Container]
      Image=docker.io/library/traefik:v3.7
      ContainerName=traefik-local-proxy
      Network=local-proxy.network
      PublishPort=127.0.0.1:80:80
      Volume=%t/podman/podman.sock:/var/run/docker.sock
      Exec=--entrypoints.web.address=:80 --providers.docker=true --providers.docker.endpoint=unix:///var/run/docker.sock --providers.docker.exposedbydefault=false --providers.docker.network=local-proxy --log.level=INFO

      [Service]
      Restart=on-failure
      RestartSec=2s
      TimeoutStartSec=900

      [Install]
      WantedBy=default.target
    '';
  };

  home.persistence."/persist" = {
    directories = [
      ".local/share/containers"
    ];
  };
}
