{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.dbus;
  # Use the same generator as NixOS so security policies, AppArmor and the
  # privileged helper are configured upstream. Only prune activation lookups.
  original = pkgs.makeDBusConf.override {
    inherit (cfg) apparmor;
    dbus = cfg.dbusPackage;
    suidHelper = "${config.security.wrapperDir}/dbus-daemon-launch-helper";
    serviceDirectories = cfg.packages;
  };
  filtered = pkgs.runCommand "dbus-service-discovery" { } ''
    mkdir "$out"
    ${pkgs.python3}/bin/python ${./dbus-discovery.py} ${original} ${config.system.path} "$out"
  '';
in
{
  config = lib.mkIf (cfg.enable && cfg.implementation == "broker") {
    environment.etc."dbus-1".source = lib.mkForce filtered;
    systemd.services.dbus-broker.restartTriggers = [ filtered ];
    systemd.user.services.dbus-broker.restartTriggers = [ filtered ];
  };
}
