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
      (python3.withPackages (p: [
        p.pygobject3
        p.pillow
      ]))
      sway-unwrapped
    ];
    LAYOUT_TEST = ./mako-layout.py;
    PRESENTATION_TEST = ./presentation.py;
    PRESENTATION_SOURCE = ../home/drew/scripts/presentation.py;
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    timeout 45 dbus-run-session --config-file=${pkgs.dbus}/share/dbus-1/session.conf -- bash ${./mako-themes.sh} ${theme "light"} ${theme "dark"}
    touch "$out"
  ''
