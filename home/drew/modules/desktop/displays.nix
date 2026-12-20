{
  displayLayout,
  lib,
  pkgs,
  theme,
  ...
}:

let
  outputs = map (
    display:
    "output ${display.name} resolution ${toString display.width}x${toString display.height} position ${toString display.x},${toString display.y}"
  ) displayLayout;
  workspaces = lib.concatMap (
    display:
    map (number: {
      inherit number;
      inherit (display) name;
    }) display.workspaces
  ) displayLayout;
  byNumber = lib.sort (a: b: a.number < b.number) workspaces;
  assignments = map (ws: "workspace ${toString ws.number} output ${ws.name}") byNumber;
  backgrounds = map (
    display:
    "output ${display.name} bg $HOME/.local/share/wallpapers/${theme.id}/${display.name}.jpg fill"
  ) displayLayout;

  gammastepStatus = pkgs.writeShellApplication {
    name = "gammastep-status";
    runtimeInputs = with pkgs; [
      gammastep
      jq
      systemd
    ];
    text = builtins.readFile ../../scripts/gammastep-status.sh;
  };
  gammastepToggle = pkgs.writeShellApplication {
    name = "gammastep-toggle";
    runtimeInputs = with pkgs; [
      systemd
      libnotify
    ];
    text = builtins.readFile ../../scripts/gammastep-toggle.sh;
  };
in
{
  home.packages = with pkgs; [
    gammastepToggle
    gammastepStatus
  ];
  services.gammastep = {
    enable = true;
    provider = "manual";
    latitude = "0.0";
    longitude = "0.0";
    temperature = {
      day = 5200;
      night = 4400;
    };
    settings = {
      general = {
        brightness-day = 1.0;
        brightness-night = 0.8;
        gamma = 0.9;
        fade = 1;
        adjustment-method = "wayland";
      };
    };
  };
  assertions = [
    {
      assertion =
        lib.allUnique (map (d: d.name) displayLayout) && map (w: w.number) byNumber == lib.range 1 10;
      message = "Displays must be unique and assign workspaces 1 through 10 exactly once.";
    }
  ];
  xdg.configFile = {
    "sway/config.local".text = lib.concatLines (outputs ++ assignments);
    "sway/wallpapers.conf".text = lib.concatLines backgrounds;
  };
  xdg.dataFile = import ./wallpapers.nix { inherit lib pkgs displayLayout; };

  home.persistence."/persist" = {
    directories = [
      ".wallpapers"
    ];
  };
}
