{ pkgs, impermanence }:

let
  rollbackModule = ../modules/nixos/btrfs-impermanence.nix;
in
pkgs.testers.runNixOSTest {
  name = "btrfs-rollback";

  defaults.virtualisation = {
    diskImage = null;
    emptyDiskImages = [ 512 ];
  };

  nodes.installer = {
    environment.systemPackages = [
      pkgs.btrfs-progs
      pkgs.lvm2
    ];
  };

  nodes.machine = {
    imports = [
      impermanence.nixosModules.impermanence
      rollbackModule
    ];
    boot.initrd.services.lvm.enable = true;

    # The VM harness overrides fileSystems to mount its shared Nix store.
    # Include the production mounts alongside those shares.
    virtualisation.useDefaultFilesystems = false;
    virtualisation.rootDevice = "/dev/vg/nixos";
    virtualisation.fileSystems = (import rollbackModule { inherit pkgs; }).fileSystems;
  };

  testScript = ''
    installer.wait_for_unit("multi-user.target")
    installer.succeed(
        "vgcreate vg /dev/vda",
        "lvcreate -l 100%FREE -n nixos vg",
        "mkfs.btrfs /dev/vg/nixos",
        "mount --mkdir /dev/vg/nixos /mnt",
        "btrfs subvolume create /mnt/root /mnt/nix /mnt/persist",
        "mkdir -p /mnt/root/{boot,nix,persist}",
        "btrfs subvolume snapshot -r /mnt/root /mnt/root-blank",
        "umount /mnt",
    )
    installer.shutdown()
    (installer.state_dir / "empty0.qcow2").rename(machine.state_dir / "empty0.qcow2")

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")
    machine.succeed(
        "test \"$(findmnt -n -o FSROOT /)\" = /root",
        "test \"$(findmnt -n -o FSROOT /persist)\" = /persist",
        "echo ephemeral > /rollback-marker",
        "cat /proc/sys/kernel/random/boot_id > /persist/rollback-marker",
    )
    first_boot = machine.succeed("cat /persist/rollback-marker").strip()
    machine.reboot()
    machine.wait_for_unit("multi-user.target")
    assert machine.succeed("cat /proc/sys/kernel/random/boot_id").strip() != first_boot
    assert machine.succeed("cat /persist/rollback-marker").strip() == first_boot
    machine.succeed(
        "test ! -e /rollback-marker",
        "journalctl -b UNIT=rollback-btrfs-root.service JOB_RESULT=done -g 'Finished'",
    )
  '';
}
