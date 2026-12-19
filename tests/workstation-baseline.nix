# Apply to the host configuration. Compare hashes, never dump file contents.
config:
let
  home = config.home-manager.users.drew;
  packages = map (pkg: pkg.name);
  persistence = store: {
    directories = map (item: item.directory) store.directories;
    files = map (item: item.file) store.files;
  };
  hash = builtins.hashString "sha256";
in
{
  system = config.system.build.toplevel.outPath;
  systemPackages = packages config.environment.systemPackages;
  homePackages = packages home.home.packages;
  systemPersistence = persistence config.environment.persistence."/persist";
  homePersistence = persistence home.home.persistence."/persist";
  systemServices = builtins.attrNames config.systemd.services;
  userServices = builtins.attrNames home.systemd.user.services;
  pam = builtins.mapAttrs (_: service: hash service.text) config.security.pam.services;
  homeFiles = builtins.mapAttrs (_: file: hash (toString file.source)) home.home.file;
}
