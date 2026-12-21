{
  lib,
  pkgs,
  theme,
  ...
}:

let
  projectLauncher = pkgs.writeShellApplication {
    name = "project-launcher";
    text = ''
      # Keep the normal profile (including the wrapped Neovim) first in
      # new tmux servers and Fish shells.
      export PATH="$PATH:${
        lib.makeBinPath (
          with pkgs;
          [
            alacritty
            direnv
            fish
            fzf
            libnotify
            sway
            tmux
            zoxide
          ]
        )
      }"
      exec ${pkgs.python3}/bin/python3 -I ${../../scripts/project-launcher.py}
    '';
  };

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
    projectLauncher
    toggleCapsEscape
  ];
  xdg.configFile = {
    "sway/config".source = ../../config/sway/config;
    "wofi/config".source = ../../config/wofi/config;
    "wofi/style.css".text = theme.wofiStyle;
  };
}
