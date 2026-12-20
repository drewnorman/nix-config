{ pkgs, theme, ... }:

{
  xdg.configFile = {
    "mako/config" = {
      text = theme.makoConfig;
      onChange = ''
        # Home Manager also runs before the graphical session exists.
        (
          export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
          if [ -S "$XDG_RUNTIME_DIR/bus" ] && ${pkgs.systemd}/bin/systemctl --user is-active --quiet mako.service; then
            ${pkgs.systemd}/bin/systemctl --user reload mako.service
          fi
        )
      '';
    };
  };
}
