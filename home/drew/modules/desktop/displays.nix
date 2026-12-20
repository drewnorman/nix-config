{ pkgs, theme, ... }:

let
  papercolorLightTheme = import ../../themes.nix { variant = "light"; };
  papercolorDarkTheme = import ../../themes.nix { variant = "dark"; };
  wallpaperFallback = ../../assets/wallpapers/white.jpg;
  papercolorLightWallpaper = ../../assets/wallpapers/papercolor-light.jpg;
  papercolorDarkWallpaper = ../../assets/wallpapers/papercolor-dark.jpg;
  wallpaperSource = path: if builtins.pathExists path then path else wallpaperFallback;
  wallpaperSlices =
    pkgs.runCommand "papercolor-wallpaper-slices" { nativeBuildInputs = [ pkgs.imagemagick ]; }
      ''
        mkdir -p "$out/papercolor-light" "$out/papercolor-dark"

        magick "${wallpaperSource papercolorLightWallpaper}" \
          -resize 5760x1200^ \
          -gravity center \
          -extent 5760x1200 \
          -fill ${papercolorLightTheme.wallpaperColorize.color} \
          -colorize ${toString papercolorLightTheme.wallpaperColorize.amount}% \
          "$TMPDIR/papercolor-light-canvas.jpg"

        magick "${wallpaperSource papercolorDarkWallpaper}" \
          -resize 5760x1200 \
          -background black \
          -gravity north \
          -extent 5760x1200 \
          -fill ${papercolorDarkTheme.wallpaperColorize.color} \
          -colorize ${toString papercolorDarkTheme.wallpaperColorize.amount}% \
          "$TMPDIR/papercolor-dark-canvas.jpg"

        for theme in papercolor-light papercolor-dark; do
          magick "$TMPDIR/$theme-canvas.jpg" -crop 1920x1200+0+0 "$out/$theme/eDP-1.jpg"
          magick "$TMPDIR/$theme-canvas.jpg" -crop 1920x1080+1920+0 "$out/$theme/HDMI-A-1.jpg"
          magick "$TMPDIR/$theme-canvas.jpg" -crop 1920x1080+3840+0 "$out/$theme/DP-2.jpg"
        done
      '';
  swayWallpaperConfig = ''
    output eDP-1 bg $HOME/.local/share/wallpapers/${theme.id}/eDP-1.jpg fill
    output HDMI-A-1 bg $HOME/.local/share/wallpapers/${theme.id}/HDMI-A-1.jpg fill
    output DP-2 bg $HOME/.local/share/wallpapers/${theme.id}/DP-2.jpg fill
  '';
  gammastepStatus = pkgs.writeShellApplication {
    name = "gammastep-status";
    runtimeInputs = with pkgs; [
      gammastep
      jq
      systemd
    ];
    text = builtins.readFile ../../scripts/gammastep-status.sh;
  };
  gammastepToggle = pkgs.writeShellApplication {
    name = "gammastep-toggle";
    runtimeInputs = with pkgs; [
      systemd
      libnotify
    ];
    text = builtins.readFile ../../scripts/gammastep-toggle.sh;
  };
in
{
  home.packages = with pkgs; [
    gammastepToggle
    gammastepStatus
  ];
  services.gammastep = {
    enable = true;
    provider = "manual";
    latitude = "0.0";
    longitude = "0.0";
    temperature = {
      day = 5200;
      night = 4400;
    };
    settings = {
      general = {
        brightness-day = 1.0;
        brightness-night = 0.8;
        gamma = 0.9;
        fade = 1;
        adjustment-method = "wayland";
      };
    };
  };
  xdg.configFile = {
    "sway/wallpapers.conf".text = swayWallpaperConfig;
  };
  xdg.dataFile = {
    "wallpapers/white.jpg".source = ../../assets/wallpapers/white.jpg;
    "wallpapers/papercolor-light.jpg".source = wallpaperSource papercolorLightWallpaper;
    "wallpapers/papercolor-dark.jpg".source = wallpaperSource papercolorDarkWallpaper;
    "wallpapers/papercolor-light".source = "${wallpaperSlices}/papercolor-light";
    "wallpapers/papercolor-dark".source = "${wallpaperSlices}/papercolor-dark";
  };

  home.persistence."/persist" = {
    directories = [
      ".wallpapers"
    ];
  };
}
