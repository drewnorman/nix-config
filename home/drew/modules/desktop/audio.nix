{ pkgs, ... }:

let
  airpodsConnect = pkgs.writeShellScriptBin "airpods-connect" ''
    ${pkgs.libnotify}/bin/notify-send -t 3000 "Connecting AirPods Pro 3..."
    if ${pkgs.bluez}/bin/bluetoothctl power on && ${pkgs.bluez}/bin/bluetoothctl connect REDACTED; then
      sleep 1
      sink="$(${pkgs.pulseaudio}/bin/pactl list short sinks | ${pkgs.gawk}/bin/awk '/bluez_output\.REDACTED/ { print $2; exit }')"
      if [ -n "$sink" ]; then
        ${pkgs.pulseaudio}/bin/pactl set-default-sink "$sink" || true
      fi
      ${pkgs.libnotify}/bin/notify-send -t 3000 "AirPods Pro 3 connected."
    else
      ${pkgs.libnotify}/bin/notify-send -t 3000 "AirPods Pro 3 failed to connect."
    fi
  '';

  airpodsDisconnect = pkgs.writeShellScriptBin "airpods-disconnect" ''
    ${pkgs.libnotify}/bin/notify-send -t 3000 "Disconnecting AirPods Pro 3..."
    ${pkgs.bluez}/bin/bluetoothctl disconnect REDACTED && \
      ${pkgs.libnotify}/bin/notify-send -t 3000 "AirPods Pro 3 disconnected." || \
      ${pkgs.libnotify}/bin/notify-send -t 3000 "AirPods Pro 3 failed to disconnect."
  '';

in
{
  home.packages = with pkgs; [
    airpodsConnect
    airpodsDisconnect
    pavucontrol
  ];

  home.persistence."/persist" = {
    directories = [
      ".config/pulse"
    ];
  };
}
