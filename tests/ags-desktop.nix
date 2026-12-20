{
  pkgs,
  drew,
  pipewireConfig,
}:
let
  inherit (drew.programs) ags;
  cli = ags.package.override { inherit (ags) extraPackages; };
  style =
    variant:
    pkgs.writeText "ags-${variant}.scss" (import ../home/drew/themes.nix { inherit variant; }).agsStyle;
in
pkgs.writeShellApplication {
  name = "check-desktop";
  runtimeInputs = with pkgs; [
    cli
    bash
    coreutils
    dbus
    findutils
    gnugrep
    gnused
    gawk
    gtk4.dev
    procps
    sway-unwrapped
    pipewire
    pulseaudio
    jq
    wireplumber
  ];
  text = ''
    export AGS_CONFIG=${ags.configDir}
    export PULSE_CONFIG=${pkgs.pipewire}/share/pipewire/pipewire-pulse.conf
    export OBS_CONFIG=${pipewireConfig}/pipewire-pulse.conf.d/90-obs-bus.conf
    export SWAY_BIN=${pkgs.sway-unwrapped}/bin/sway
    for style in ${style "light"} ${style "dark"}; do
      echo "Checking $style"
      bash ${./ags}/desktop.sh "$style"
    done
  '';
}
