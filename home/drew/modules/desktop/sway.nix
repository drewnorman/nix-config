{ pkgs, theme, ... }:

let
  lockScreen = pkgs.writeShellApplication {
    name = "lock-screen";
    runtimeInputs = [ pkgs.swaylock-effects ];
    runtimeEnv = {
      LOCK_RING = theme.lockRing;
      LOCK_KEY = theme.lockKey;
      LOCK_INSIDE = theme.lockInside;
      LOCK_TEXT = theme.lockText;
      LOCK_VER = theme.lockVer;
      LOCK_WRONG = theme.lockWrong;
    };
    text = builtins.readFile ../../scripts/lock-screen.sh;
  };

  toggleCapsEscape = pkgs.writeShellApplication {
    name = "toggle-caps-escape";
    runtimeInputs = with pkgs; [
      coreutils
      sway
      libnotify
    ];
    text = builtins.readFile ../../scripts/toggle-caps-escape.sh;
  };
in
{
  home.packages = with pkgs; [
    lockScreen
    toggleCapsEscape
  ];
  xdg.configFile = {
    "sway/config".source = ../../config/sway/config;
    "sway/config.local".source = ../../config/sway/config.local;
    "wofi/config".source = ../../config/wofi/config;
    "wofi/style.css".text = theme.wofiStyle;
  };
}
