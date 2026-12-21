{ pkgs, drew }:

let
  swayConfig = drew.xdg.configFile."sway/config".source;
  screenshot = pkgs.lib.findFirst (
    p: p.name == "screenshot"
  ) (throw "Missing screenshot helper") drew.home.packages;
  keyboard = "${pkgs.wtype.src}/protocol/virtual-keyboard-unstable-v1.xml";
  pointer = "${pkgs.wlr-protocols}/share/wlr-protocols/unstable/wlr-virtual-pointer-unstable-v1.xml";
  python = pkgs.python3.withPackages (p: [ p.pillow ]);
in
pkgs.runCommand "screenshot-workflow-test"
  {
    nativeBuildInputs = with pkgs; [
      screenshot
      stdenv.cc
      pkg-config
      wayland-scanner
      wayland
      dbus
      sway-unwrapped
      swaybg
      wl-clipboard
      libxkbcommon
      grim
      python
    ];
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    wayland-scanner client-header ${pointer} pointer.h
    wayland-scanner private-code ${pointer} pointer.c
    wayland-scanner client-header ${keyboard} keyboard.h
    wayland-scanner private-code ${keyboard} keyboard.c
    cc -I. ${./screenshot-seat.c} pointer.c keyboard.c -o seat $(pkg-config --cflags --libs wayland-client xkbcommon)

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
