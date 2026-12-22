{ osConfig, pkgs, ... }:

let
  airpods =
    action:
    pkgs.writeShellApplication {
      name = "airpods-${action}";
      runtimeInputs = with pkgs; [
        bluez
        coreutils
        gawk
        libnotify
        pulseaudio
      ];
      runtimeEnv = {
        ACTION = action;
        AIRPODS_ADDRESS_FILE = osConfig.sops.secrets.airpods-address.path or "";
      };
      text = builtins.readFile ../../scripts/airpods.sh;
    };
in
{
  home.packages = with pkgs; [
    (airpods "connect")
    (airpods "disconnect")
    pavucontrol
  ];

  home.persistence."/persist" = {
    directories = [
      ".config/pulse"
    ];
  };
}
