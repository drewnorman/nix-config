{
  config,
  lib,
  pkgs,
  ...
}:

{
  # The installer can still bootstrap before machine secrets are provisioned.
  sops = lib.mkIf (builtins.pathExists ../../secrets/x1c-g9.yaml) {
    templates."gammastep.ini" = {
      owner = "drew";
      mode = "0400";
      file =
        (pkgs.formats.ini { }).generate "gammastep.ini"
          config.home-manager.users.drew.services.gammastep.settings;
    };

    secrets =
      lib.genAttrs
        [
          "gammastep-latitude"
          "gammastep-longitude"
          "airpods-address"
          "firefox-personal-directory"
          "firefox-work-directory"
        ]
        (name: {
          sopsFile = ../../secrets/x1c-g9-workstation.yaml;
          # Only the rendered INI needs to be readable by the desktop user.
          owner = if lib.hasPrefix "gammastep-" name then "root" else "drew";
          mode = "0400";
        });
  };
}
