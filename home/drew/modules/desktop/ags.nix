{
  displayLayout,
  inputs,
  pkgs,
  theme,
  ...
}:

let
  # WirePlumber manages real and virtual microphones under the same default.
  # Astal otherwise keeps reporting the previous physical mic after selecting OBS Mic.
  astal = inputs.astal.packages.${pkgs.stdenv.hostPlatform.system};
  wireplumber = astal.wireplumber.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace src/node.c \
        --replace-fail 'astal_wp_media_class_from_string(value);' \
          'astal_wp_media_class_from_string(g_strcmp0(value, "Audio/Source/Virtual") == 0 ? "Audio/Source" : value);'
      substituteInPlace src/endpoint.c \
        --replace-fail 'wp_pipewire_object_get_property(WP_PIPEWIRE_OBJECT(node), "media.class");' \
          'wp_pipewire_object_get_property(WP_PIPEWIRE_OBJECT(node), "media.class");
          if (g_strcmp0(media_class, "Audio/Source/Virtual") == 0) media_class = "Audio/Source";'
    '';
  });
  # AGS tracks live connectors. Physical matching belongs to Sway and Kanshi.
  monitors = map (
    d:
    removeAttrs d [
      "serialKey"
      "makeModel"
    ]
  ) displayLayout;
  layout = pkgs.writeText "display-layout.ts" "export const displays = ${builtins.toJSON monitors}";
  agsConfig = pkgs.runCommand "drew-ags-config" { } ''
    mkdir -p "$out"
    cp ${layout} "$out/display-layout.ts"
    echo 'export const tiledOpacity = ${builtins.toJSON theme.alacrittyOpacity}' > "$out/terminal-theme.ts"
    cp -r ${../../config/ags}/. "$out/"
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
      with astal;
      [
        bluetooth
        tray
        wireplumber
      ]
      ++ (with pkgs; [
        brightnessctl
        coreutils
        libgudev
        sway
        systemd
        tailscale
      ]);
  };
}
