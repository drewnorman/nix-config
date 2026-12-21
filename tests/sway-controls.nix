{ pkgs, drew }:

let
  sway = drew.xdg.configFile."sway/config".source;
  layout = drew.xdg.configFile."sway/config.local".source;
  mock = pkgs.writeShellScript "record-shortcut" ''
    printf '%s %s\n' "''${0##*/}" "$*" >> "$HOME/commands"
  '';
in
pkgs.runCommand "sway-controls-test"
  {
    nativeBuildInputs = with pkgs; [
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
    for command in project-launcher clipboard-history screenshot lock-screen poweroff reboot; do
      ln -s ${mock} "bin/$command"
    done
    # Keep all binding modes together, without running session startup commands.
    grep -E '^(set |mode |[[:space:]]*bindsym |})' ${sway} > sway.conf
    sed -e 's/eDP-1/HEADLESS-1/g' -e 's/HDMI-A-1/HEADLESS-2/g' -e 's/DP-2/HEADLESS-3/g' \
      ${layout} >> sway.conf
    env -i PATH="$PWD/bin:$PATH" HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/runtime" \
      FONTCONFIG_FILE="$FONTCONFIG_FILE" LIBGL_ALWAYS_SOFTWARE=1 \
      __EGL_VENDOR_LIBRARY_DIRS=${pkgs.mesa}/share/glvnd/egl_vendor.d \
      dbus-run-session --config-file=${./ags/private.conf} -- \
      timeout 30 python3 -B ${./sway-controls.py}
    touch "$out"
  ''
