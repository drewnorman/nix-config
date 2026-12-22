{
  config,
  displayLayout,
  lib,
  osConfig,
  pkgs,
  theme,
  ...
}:

let
  templates = osConfig.sops.templates;
  gammastepConfigured = templates ? "gammastep.ini";
  profiles = templates ? "display-profiles.conf";
  selector = d: if profiles && d ? serialKey then ''"$display_${d.serialKey}"'' else d.name;
  # LogFilterPatterns is system-only. Keep the daemon as the main process
  # and redact full, quoted monitor descriptions before they reach journald.
  kanshi = pkgs.writeShellScript "start-kanshi" ''
    exec ${pkgs.kanshi}/bin/kanshi "$@" 2> >(${pkgs.gnused}/bin/sed -u -E "s/'[^']* [^']*'/'[monitor]'/g" >&2)
  '';
  # A Sway reload replaces output-management state, even with the same heads.
  # Re-evaluate only an existing daemon. Login is owned by sway-session.target.
  reload = pkgs.writeShellApplication {
    name = "reload-display-profile";
    runtimeInputs = [
      pkgs.kanshi
      pkgs.util-linux
    ];
    text = ''
      exec 9>"$XDG_RUNTIME_DIR/kanshi-reload.lock"
      flock 9
      status=$(kanshictl status 2>/dev/null) || exit 0
      # Kanshi 1.9 frees the old configuration on reload, including any
      # in-flight profile. A pending modeset is already applying our layout.
      case "$status" in
        *"Pending profile:"*|"Current profile: (none)") exit 0 ;;
      esac
      kanshictl reload
    '';
  };
  includes = lib.optionals profiles [
    "include ${templates."display-ids.conf".path}"
    "exec_always ${lib.getExe reload}"
  ];
  workspaces = lib.concatMap (
    display:
    map (number: {
      inherit number;
      name = selector display;
    }) display.workspaces
  ) displayLayout;
  byNumber = lib.sort (a: b: a.number < b.number) workspaces;
  # Sway saves this ordered list at workspace creation. Evacuation keeps
  # the preferred owner, whereas an explicit workspace move promotes its target.
  laptop = (builtins.head displayLayout).name;
  assignments = map (
    ws:
    "workspace ${toString ws.number} output ${ws.name}"
    + lib.optionalString (ws.name != laptop) " ${laptop}"
  ) byNumber;
  backgrounds = [
    "set $panorama $HOME/.local/share/wallpapers/${theme.id}"
  ]
  ++ map (display: "output ${selector display} bg $panorama/${display.name}.jpg fill") displayLayout;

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
      util-linux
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
  services.kanshi = lib.mkIf profiles {
    enable = true;
    systemdTarget = "sway-session.target";
    settings = [ { include = templates."display-profiles.conf".path; } ];
  };
  systemd.user.services.kanshi.Service.ExecStart = lib.mkIf profiles (
    lib.mkForce [ (toString kanshi) ]
  );
  services.gammastep = lib.mkIf gammastepConfigured {
    enable = true;
    # Verbose output includes the location.
    enableVerboseLogging = false;
    provider = "manual";
    latitude = osConfig.sops.placeholder.gammastep-latitude;
    longitude = osConfig.sops.placeholder.gammastep-longitude;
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
    # Keep the service and status helper on Home Manager's standard path.
    # The host renders these settings with the coordinates at activation.
    "gammastep/config.ini" = lib.mkIf gammastepConfigured {
      source = lib.mkForce (config.lib.file.mkOutOfStoreSymlink templates."gammastep.ini".path);
    };
    "sway/config.local".text = lib.concatLines (includes ++ assignments);
    "sway/wallpapers.conf".text = lib.concatLines backgrounds;
  };
  xdg.dataFile = import ./wallpapers.nix { inherit lib pkgs displayLayout; };

  home.persistence."/persist" = {
    directories = [
      ".wallpapers"
    ];
  };
}
