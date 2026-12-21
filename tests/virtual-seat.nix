{ pkgs }:

let
  keyboard = "${pkgs.wtype.src}/protocol/virtual-keyboard-unstable-v1.xml";
  pointer = "${pkgs.wlr-protocols}/share/wlr-protocols/unstable/wlr-virtual-pointer-unstable-v1.xml";
in
pkgs.runCommand "virtual-seat"
  {
    nativeBuildInputs = with pkgs; [
      stdenv.cc
      pkg-config
      wayland-scanner
      wayland
      libxkbcommon
    ];
  }
  ''
    wayland-scanner client-header ${pointer} pointer.h
    wayland-scanner private-code ${pointer} pointer.c
    wayland-scanner client-header ${keyboard} keyboard.h
    wayland-scanner private-code ${keyboard} keyboard.c
    mkdir -p "$out/bin"
    cc -I. ${./virtual-seat.c} pointer.c keyboard.c -o "$out/bin/virtual-seat" $(pkg-config --cflags --libs wayland-client xkbcommon)
  ''
