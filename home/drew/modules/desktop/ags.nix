{
  displayLayout,
  inputs,
  pkgs,
  theme,
  ...
}:

let
  layout = pkgs.writeText "display-layout.ts" "export const displays = ${builtins.toJSON displayLayout}";
  agsConfig = pkgs.runCommand "drew-ags-config" { } ''
    mkdir -p "$out"
    cp ${layout} "$out/display-layout.ts"
    cp ${../../config/ags/app.tsx} "$out/app.tsx"
    cp ${../../config/ags/Bar.tsx} "$out/Bar.tsx"
    cp ${pkgs.writeText "drew-ags-style.scss" theme.agsStyle} "$out/style.scss"
  '';
in
{
  imports = [ inputs.ags.homeManagerModules.default ];
  programs.ags = {
    enable = true;
    configDir = agsConfig;
    systemd.enable = true;
    extraPackages =
      with inputs.astal.packages.${pkgs.stdenv.hostPlatform.system};
      [
        battery
        bluetooth
        brightness
        network
        tray
        wireplumber
      ]
      ++ (with pkgs; [
        bash
        brightnessctl
        coreutils
        gawk
        gammastep
        gnused
        iproute2
        jq
        procps
        pulseaudio
        sway
        systemd
        tailscale
        wireplumber
      ]);
  };
}
