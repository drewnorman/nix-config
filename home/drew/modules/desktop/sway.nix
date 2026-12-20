{ pkgs, theme, ... }:

let
  lockScreen = pkgs.writeShellScriptBin "lock-screen" ''
    # Only the idle timeout allows accidental input to dismiss the lock.
    grace=0
    if [ "''${1:-}" = "--idle" ]; then
      grace=2
    fi

    exec ${pkgs.swaylock-effects}/bin/swaylock \
      --daemonize \
      --screenshots \
      --clock \
      --indicator \
      --indicator-radius 100 \
      --indicator-thickness 7 \
      --effect-blur 7x5 \
      --effect-vignette 0.5:0.5 \
      --ring-color ${theme.lockRing} \
      --key-hl-color ${theme.lockKey} \
      --line-color 00000000 \
      --inside-color ${theme.lockInside} \
      --separator-color 00000000 \
      --text-color ${theme.lockText} \
      --text-clear-color ${theme.lockText} \
      --text-caps-lock-color ${theme.lockText} \
      --text-ver-color ${theme.lockVer} \
      --text-wrong-color ${theme.lockWrong} \
      --layout-text-color ${theme.lockText} \
      --grace "$grace" \
      --fade-in 0.2
  '';

  toggleCapsEscape = pkgs.writeShellScriptBin "toggle-caps-escape" ''
    state_file="/tmp/caps-escape-swap"

    if [ -f "$state_file" ]; then
      ${pkgs.sway}/bin/swaymsg 'input type:keyboard xkb_options ""'
      rm "$state_file"
      ${pkgs.libnotify}/bin/notify-send -t 3000 "Caps/Escape swap disabled."
    else
      ${pkgs.sway}/bin/swaymsg 'input type:keyboard xkb_options caps:swapescape'
      touch "$state_file"
      ${pkgs.libnotify}/bin/notify-send -t 3000 "Caps/Escape swap enabled."
    fi
  '';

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
