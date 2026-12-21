{ pkgs, drew }:

let
  swayConfig = drew.xdg.configFile."sway/config".source;
  screenshot = pkgs.lib.findFirst (
    p: p.name == "screenshot"
  ) (throw "Missing screenshot helper") drew.home.packages;
  python = pkgs.python3.withPackages (p: [ p.pillow ]);
in
pkgs.runCommand "screenshot-workflow-test"
  {
    nativeBuildInputs = with pkgs; [
      screenshot
      (import ./virtual-seat.nix { inherit pkgs; })
      dbus
      sway-unwrapped
      swaybg
      wl-clipboard
      grim
      python
    ];
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    mkdir -m 700 home runtime
    grep -E '^set \$mod |^bindsym .*Print exec screenshot ' ${swayConfig} > bindings
    env -i PATH="$PATH" HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/runtime" \
      FONTCONFIG_FILE="$FONTCONFIG_FILE" LIBGL_ALWAYS_SOFTWARE=1 \
      __EGL_VENDOR_LIBRARY_DIRS=${pkgs.mesa}/share/glvnd/egl_vendor.d \
      GTK_A11Y=none GDK_BACKEND=wayland GSK_RENDERER=cairo \
      dbus-run-session --config-file=${./ags/private.conf} -- \
      timeout 60 python3 -B ${./screenshots.py} ${../home/drew/scripts/screenshot.py}
    touch "$out"
  ''
