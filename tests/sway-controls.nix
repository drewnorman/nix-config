{ pkgs, drew }:

let
  sway = drew.xdg.configFile."sway/config".source;
  layout = drew.xdg.configFile."sway/config.local".source;
  dimPanel = pkgs.lib.findFirst (
    p: p.name == "dim-panel"
  ) (throw "Missing panel dimmer") drew.home.packages;
  mock = pkgs.writeShellScript "record-shortcut" ''
    echo "''${0##*/}" "$@" >> "$HOME/commands"
    if [[ -e $HOME/unavailable ]]; then exit 1; fi
    case "$*" in
      "-d intel_backlight max") echo 19393 ;;
      "-d intel_backlight get") cat "$HOME/level" ;;
    esac
  '';
in
pkgs.runCommand "sway-controls-test"
  {
    nativeBuildInputs = with pkgs; [
      dimPanel
      (import ./virtual-seat.nix { inherit pkgs; })
      alacritty
      dbus
      python3
      sway-unwrapped
    ];
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    mkdir -m 700 home runtime bin
    for command in project-launcher clipboard-history screenshot lock-screen poweroff reboot \
      wpctl playerctl brightnessctl; do
      ln -s ${mock} "bin/$command"
    done
    # Keep all binding modes together, without running session startup commands.
    grep -E '^(set |mode |[[:space:]]*bindsym |})' ${sway} > sway.conf
    # These controls need fixed synthetic geometry, independent of Kanshi.
    for number in 1 2 3; do
      echo "output HEADLESS-$number pos $(((number - 1) * 1920)) 0" >> sway.conf
    done
    grep '^workspace ' ${layout} | sed -e 's/eDP-1/HEADLESS-1/g' \
      -e 's/"[$]display_center"/HEADLESS-2/g' -e 's/"[$]display_right"/HEADLESS-3/g' >> sway.conf
    env -i PATH="$PWD/bin:$PATH" HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/runtime" \
      FONTCONFIG_FILE="$FONTCONFIG_FILE" LIBGL_ALWAYS_SOFTWARE=1 \
      __EGL_VENDOR_LIBRARY_DIRS=${pkgs.mesa}/share/glvnd/egl_vendor.d \
      dbus-run-session --config-file=${./ags/private.conf} -- \
      timeout 30 python3 -B ${./sway-controls.py}
    touch "$out"
  ''
