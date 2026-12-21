{ pkgs, ... }:

let
  tools = with pkgs; [
    btrfs-progs
    coreutils
    gnused
    util-linux
  ];
in
{
  boot.initrd.supportedFilesystems = [ "btrfs" ];
  boot.initrd.systemd.storePaths = tools;

  boot.initrd.systemd.services.rollback-btrfs-root = {
    description = "Rollback BTRFS root subvolume to blank snapshot";
    requiredBy = [ "sysroot.mount" ];
    requires = [ "dev-vg-nixos.device" ];
    after = [ "dev-vg-nixos.device" ];
    before = [ "sysroot.mount" ];
    unitConfig = {
      DefaultDependencies = false;
      AssertPathIsMountPoint = "!/sysroot";
    };
    # The switch-root transaction pulls in sysroot.mount again. Never
    # exchange an already mounted root during initrd teardown.
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      export PATH=${pkgs.lib.makeBinPath tools}
    ''
    + builtins.readFile ./rollback-btrfs-root.sh;
  };

  fileSystems."/" = {
    device = "/dev/vg/nixos";
    fsType = "btrfs";
    options = [
      "subvol=root"
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/nix" = {
    device = "/dev/vg/nixos";
    fsType = "btrfs";
    options = [
      "subvol=nix"
      "compress=zstd"
      "noatime"
    ];
  };

  fileSystems."/persist" = {
    device = "/dev/vg/nixos";
    fsType = "btrfs";
    neededForBoot = true;
    options = [
      "subvol=persist"
      "compress=zstd"
      "noatime"
    ];
  };

  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    # A scrub covers every subvolume on /dev/vg/nixos.
    fileSystems = [ "/" ];
  };

  environment.persistence."/persist" = {
    hideMounts = true;
    directories = [
      "/var/cache/tuigreet"
      "/var/lib/bluetooth"
      "/var/lib/btrfs" # Scrub progress and results
      "/var/lib/containers"
      "/var/lib/fprint"
      "/var/lib/iwd"
      "/var/lib/nixos"
      "/var/lib/systemd/timers" # Last run times for Persistent=true timers
      "/var/lib/tailscale"
      "/var/log"
    ];
    files = [
      "/etc/machine-id"
    ];
  };
}
