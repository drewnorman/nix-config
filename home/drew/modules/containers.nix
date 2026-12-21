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

  systemd.user.services.traefik-routes = {
    Unit.Description = "Discover opted-in Podman routes for local Traefik";
    Service = {
      Type = "exec";
      Environment = "PATH=${pkgs.podman}/bin:/run/wrappers/bin:/run/current-system/sw/bin";
      ExecStart = "${pkgs.python3}/bin/python3 -I ${../scripts/traefik-routes.py}";
      RuntimeDirectory = "traefik-routes";
      RuntimeDirectoryMode = "0700";
      # Keep the directory inode mounted by Traefik across service restarts.
      RuntimeDirectoryPreserve = "yes";
      Restart = "always";
      RestartSec = "3s";
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.services.traefik-local-proxy-start = {
    Unit.Description = "Start Traefik local development proxy";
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
      Requires=local-proxy.network
      Wants=traefik-routes.service
      After=traefik-routes.service local-proxy.network

      [Container]
      Image=docker.io/library/traefik:v3.7
      ContainerName=traefik-local-proxy
      Network=local-proxy.network
      PublishPort=127.0.0.1:80:80
      Volume=%t/traefik-routes:/routes:ro
      Exec=--entrypoints.web.address=:80 --providers.file.directory=/routes --providers.file.watch=true --log.level=INFO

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
