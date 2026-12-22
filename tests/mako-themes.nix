{ pkgs }:

let
  theme =
    variant:
    pkgs.writeText "mako-${variant}" (import ../home/drew/themes.nix { inherit variant; }).makoConfig;
in
pkgs.runCommand "mako-themes"
  {
    nativeBuildInputs = with pkgs; [
      dbus
      grim
      libnotify
      mako
      sway-unwrapped
    ];
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    timeout 25 dbus-run-session --config-file=${pkgs.dbus}/share/dbus-1/session.conf -- bash ${./mako-themes.sh} ${theme "light"} ${theme "dark"}
    touch "$out"
  ''
