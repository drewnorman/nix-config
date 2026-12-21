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

  screenshotPython = pkgs.python3.withPackages (p: [ p.pillow ]);
  screenshot = pkgs.writeShellApplication {
    name = "screenshot";
    runtimeInputs = with pkgs; [
      bash
      coreutils
      grim
      hyprpicker
      libnotify
      satty
      slurp
      sway-unwrapped
      wl-clipboard
    ];
    text = ''
      exec ${screenshotPython}/bin/python3 -I ${../../scripts/screenshot.py} "$@"
    '';
  };

  lockScreen = pkgs.writeShellApplication {
    name = "lock-screen";
    runtimeInputs = with pkgs; [
      coreutils
      swaylock-effects
      systemd
      util-linux
    ];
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

  dimPanel = pkgs.writeShellApplication {
    name = "dim-panel";
    text = ''
      # brightnessctl takes a raw minimum. Never brighten a lower AGS setting.
      panel=(brightnessctl -d intel_backlight)
      max=$("''${panel[@]}" max)
      current=$("''${panel[@]}" get)
      floor=$(((max + 19) / 20))
      if ((current > floor)); then
        "''${panel[@]}" -q --min-value="$floor" set 5%-
      fi
    '';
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
    dimPanel
    lockScreen
    playerctl
    projectLauncher
    screenshot
    toggleCapsEscape
  ];
  xdg.configFile = {
    "sway/config".source = ../../config/sway/config;
    "wofi/config".source = ../../config/wofi/config;
    "wofi/style.css".text = theme.wofiStyle;
  };
}
