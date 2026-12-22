{
  pkgs,
  drew,
  pipewireConfig,
}:
let
  inherit (drew.programs) ags;
  cli = ags.package.override { inherit (ags) extraPackages; };
  check =
    variant:
    let
      theme = import ../home/drew/themes.nix { inherit variant; };
      makoConfig = pkgs.writeText "mako-${variant}.conf" theme.makoConfig;
      style = pkgs.writeText "ags-${variant}.scss" theme.agsStyle;
      config = (pkgs.formats.toml { }).generate "alacritty.toml" {
        colors = theme.alacrittyColors;
        window = drew.programs.alacritty.settings.window // {
          opacity = theme.alacrittyOpacity;
        };
      };
    in
    ''
      echo "Checking ${variant}"
      bash ${./ags}/desktop.sh ${style} ${config} ${builtins.toJSON theme.alacrittyOpacity} ${makoConfig}
    '';
in
pkgs.writeShellApplication {
  name = "check-desktop";
  runtimeInputs = with pkgs; [
    cli
    alacritty
    bash
    coreutils
    dbus
    findutils
    gnugrep
    gnused
    gawk
    gtk4.dev
    grim
    libnotify
    mako
    python3
    procps
    sway-unwrapped
    pipewire
    pulseaudio
    jq
    wireplumber
  ];
  text = ''
    export AGS_CONFIG=${ags.configDir}
    export PRESENTATION_BIN=${drew.home.path}/bin/presentation-mode
    export PULSE_CONFIG=${pkgs.pipewire}/share/pipewire/pipewire-pulse.conf
    export OBS_CONFIG=${pipewireConfig}/pipewire-pulse.conf.d/90-obs-bus.conf
    export SWAY_BIN=${pkgs.sway-unwrapped}/bin/sway
    ${check "light"}
    ${check "dark"}
  '';
}
