{ pkgs, impermanence }:

let
  rollbackModule = ../modules/nixos/btrfs-impermanence.nix;
  production = import rollbackModule { inherit pkgs; };
  rollback = production.boot.initrd.systemd.services.rollback-btrfs-root;
in
assert rollback.serviceConfig.RemainAfterExit;
assert builtins.elem "sysroot.mount" rollback.requiredBy;
assert builtins.elem "sysroot.mount" rollback.before;
assert builtins.elem "dev-vg-nixos.device" rollback.requires;
assert builtins.elem "dev-vg-nixos.device" rollback.after;
pkgs.testers.runNixOSTest {
  name = "btrfs-rollback";

  defaults.networking.useDHCP = false;
  defaults.virtualisation = {
    diskImage = null;
    emptyDiskImages = [ 512 ];
  };

  nodes.installer = {
    environment.systemPackages = [
      pkgs.btrfs-progs
      pkgs.lvm2
      (pkgs.writeShellScriptBin "rollback" rollback.script)
      # Inject failures at command boundaries without any test mode in the initrd.
      (pkgs.writeShellScriptBin "interrupt" (
        ''
          btrfs() {
            if [[ $fault == snapshot && $1 == subvolume && $2 == snapshot ]]; then
              return 1
            fi
            command btrfs "$@"
          }
          mv() {
            if [[ $fault == before ]]; then exit 42; fi
            command mv "$@" || exit 1
            exit 43
          }
        ''
        + rollback.script
      ))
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
    virtualisation.fileSystems = production.fileSystems;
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
        "touch /mnt/nix/store-marker /mnt/persist/state-marker /mnt/root/keep-until-ready",
        "umount /mnt",
    )

    # Exercise failures with the actual service body on the installer disk.
    # The installer itself runs from a different root throughout.
    assert "root-blank" in installer.fail("rollback 2>&1")
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "test -f /mnt/root/keep-until-ready",
        "ln -s persist /mnt/root-blank",
        "umount /mnt",
    )
    installer.fail("rollback")
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "unlink /mnt/root-blank",
        "btrfs subvolume create /mnt/root-blank",
        "umount /mnt",
    )
    installer.fail("rollback")
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "test -f /mnt/root/keep-until-ready",
        "btrfs subvolume delete /mnt/root-blank",
        "rm /mnt/root/keep-until-ready",
        "btrfs subvolume snapshot -r /mnt/root /mnt/root/root-blank",
        "touch /mnt/root/discard-me",
        "umount /mnt",
        "rollback",
        "mount /dev/vg/nixos /mnt",
        "test ! -e /mnt/root/discard-me",
        "test ! -e /mnt/root/root-blank",
        "btrfs property get -ts /mnt/root-blank ro | grep -x ro=true",
    )
    blank_id = installer.succeed("btrfs inspect-internal rootid /mnt/root-blank").strip()
    installer.succeed(
        "btrfs subvolume delete /mnt/root",
        "umount /mnt",
        "rollback",  # Recover a missing root left by the old initrd.
        "mount /dev/vg/nixos /mnt",
        "touch /mnt/root/keep-until-ready",
        "ln -s nix /mnt/.root-rollback-123",
        "umount /mnt",
    )
    installer.fail("rollback")
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "unlink /mnt/.root-rollback-123",
        "btrfs subvolume create /mnt/.root-rollback-123",
        "umount /mnt",
    )
    assert "unrecognized" in installer.fail("rollback 2>&1")
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "btrfs subvolume delete /mnt/.root-rollback-123",
        "umount /mnt",
    )
    assert "cannot stage" in installer.fail("fault=snapshot interrupt 2>&1")
    assert installer.execute("fault=before interrupt")[0] == 42
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "test -f /mnt/root/keep-until-ready",
        "test -d /mnt/.root-rollback-*",
        "umount /mnt",
        "rollback",
        "mount /dev/vg/nixos /mnt",
        "test ! -e /mnt/root/keep-until-ready",
        "test ! -e /mnt/.root-rollback-*",
        "touch /mnt/root/before-first-boot",
        "btrfs subvolume create '/mnt/root/nested volume'",
        "btrfs subvolume create $'/mnt/root/nested volume/line\\nbreak'",
        "ln -s /mnt/persist /mnt/root/link",
        "umount /mnt",
    )
    assert installer.execute("fault=after interrupt")[0] == 43
    installer.succeed(
        "mount /dev/vg/nixos /mnt",
        "test ! -e /mnt/root/before-first-boot",
        "test -f /mnt/.root-rollback-*/before-first-boot",
        "umount /mnt",
    )
    installer.shutdown()
    (installer.state_dir / "empty0.qcow2").rename(machine.state_dir / "empty0.qcow2")

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target", timeout=60)
    machine.succeed(
        "test \"$(findmnt -n -o FSROOT /)\" = /root",
        "test \"$(findmnt -n -o FSROOT /persist)\" = /persist",
        "test ! -e /before-first-boot && test ! -e '/nested volume'",
        "test \"$(findmnt -n -o FSROOT /nix)\" = /nix",
        "test -f /nix/store-marker && test -f /persist/state-marker",
        "journalctl -b UNIT=rollback-btrfs-root.service JOB_RESULT=done -g 'Finished' -o cat | wc -l | grep -x 1",
        "echo ephemeral > /rollback-marker",
        "cat /proc/sys/kernel/random/boot_id > /persist/rollback-marker",
    )
    first_boot = machine.succeed("cat /persist/rollback-marker").strip()
    machine.reboot()
    machine.wait_for_unit("multi-user.target", timeout=60)
    assert machine.succeed("cat /proc/sys/kernel/random/boot_id").strip() != first_boot
    assert machine.succeed("cat /persist/rollback-marker").strip() == first_boot
    machine.succeed(
        "test ! -e /rollback-marker && test -f /nix/store-marker && test -f /persist/state-marker",
        "mount --mkdir -o subvolid=5 /dev/vg/nixos /mnt",
        "test ! -e /mnt/.root-rollback-*",
        f"test \"$(btrfs inspect-internal rootid /mnt/root-blank)\" = {blank_id}",
        "btrfs property get -ts /mnt/root-blank ro | grep -x ro=true",
        "umount /mnt",
        "journalctl -b UNIT=rollback-btrfs-root.service JOB_RESULT=done -g 'Finished' -o cat | wc -l | grep -x 1",
    )
  '';
}
