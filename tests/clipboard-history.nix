{ pkgs, drew }:

let
  package = name: pkgs.lib.findFirst (p: p.name == name) (throw "Missing ${name}") drew.home.packages;
  unit = drew.xdg.configFile."systemd/user/drew-clipboard.service".source;
  sway = drew.xdg.configFile."sway/config".source;
in
pkgs.testers.runNixOSTest {
  name = "clipboard-history";
  nodes.machine = {
    virtualisation.memorySize = 2048;
    networking.useDHCP = false;
    users.users.alice = {
      isNormalUser = true;
      uid = 1000;
      linger = true;
    };
    fonts.packages = [ pkgs.dejavu_fonts ];
    security.pam.services.swaylock = { };
    environment.systemPackages = with pkgs; [
      (package "clipboard-history")
      (package "lock-screen")
      (python3.withPackages (p: [ p.pillow ]))
      sway-unwrapped
      wl-clipboard
      wtype
      grim
      procps
    ];
  };

  testScript = ''
    import shlex

    machine.wait_for_unit("user@1000.service")
    machine.succeed("touch /run/clipboard-test-vm")
    command = """
      set -eu
      export XDG_RUNTIME_DIR=/run/user/1000
      mkdir -p .config/systemd/user
      cp ${unit} .config/systemd/user/drew-clipboard.service
      printf '[Unit]\\nDescription=Test session\\n' > .config/systemd/user/sway-session.target
      grep -E '^set \\$mod |^bindsym .*exec clipboard-history pick$' ${sway} > sway.conf
      systemctl --user daemon-reload
      timeout 90 python3 -u ${./clipboard-history.py}
    """
    try:
        machine.succeed("su - alice -c " + shlex.quote(command), timeout=120)
    except Exception:
        print(machine.execute("journalctl -b --no-pager _UID=1000 -n 12; tail -10 /home/alice/sway.log")[1])
        raise
  '';
}
