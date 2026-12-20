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
  waybarGammastepStatus = pkgs.writeShellScriptBin "waybar-gammastep-status" ''
        status="$(${pkgs.gammastep}/bin/gammastep -p -c "$HOME/.config/gammastep/config.ini" 2>&1 || true)"

        if systemctl --user is-active --quiet gammastep.service; then
          running="Running"
          class="unknown"
        else
          running="Stopped"
          class="stopped"
        fi

        period="$(printf '%s\n' "$status" | ${pkgs.gnused}/bin/sed -n 's/^.*Period:[[:space:]]*//p' | ${pkgs.coreutils}/bin/head -n1)"
        temperature="$(printf '%s\n' "$status" | ${pkgs.gnused}/bin/sed -n 's/^.*Color temperature:[[:space:]]*//p' | ${pkgs.coreutils}/bin/head -n1)"
        brightness="$(printf '%s\n' "$status" | ${pkgs.gnused}/bin/sed -n 's/^.*Brightness:[[:space:]]*//p' | ${pkgs.coreutils}/bin/head -n1)"

        [ -n "$period" ] || period="Unknown"
        [ -n "$temperature" ] || temperature="Unknown"
        [ -n "$brightness" ] || brightness="Unknown"

        if [ "$running" = "Running" ]; then
          case "$period" in
            Daytime) class="daytime" ;;
            Night) class="night" ;;
            Transition) class="transition" ;;
            *) class="unknown" ;;
          esac
        fi

        case "$class" in
          daytime) icon="󱩎" ;;
          night) icon="󱩍" ;;
          transition) icon="󱩏" ;;
          *) icon="󱩐" ;;
        esac

        tooltip="Gammastep: $running
    Period: $period
    Temperature: $temperature
    Brightness: $brightness"

          ${pkgs.jq}/bin/jq -cn \
            --arg text "$icon" \
            --arg tooltip "$tooltip" \
            --arg class "$class" \
            '{text: $text, tooltip: $tooltip, class: $class}'
  '';

  waybarGammastepToggle = pkgs.writeShellScriptBin "waybar-gammastep-toggle" ''
    if systemctl --user is-active --quiet gammastep.service; then
      ${pkgs.libnotify}/bin/notify-send -t 5000 "Gammastep disabling..."
      systemctl --user stop gammastep.service
      ${pkgs.libnotify}/bin/notify-send -t 3000 "Gammastep disabled."
    else
      ${pkgs.libnotify}/bin/notify-send -t 5000 "Gammastep enabling..."
      systemctl --user start gammastep.service
      ${pkgs.libnotify}/bin/notify-send -t 3000 "Gammastep enabled."
    fi

    ${pkgs.coreutils}/bin/sleep 0.5
  '';

in
{
  home.packages = with pkgs; [
    waybarGammastepToggle
    waybarGammastepStatus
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
