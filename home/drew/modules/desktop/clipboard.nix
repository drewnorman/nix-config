{ pkgs, theme, ... }:

let
  # Keep the regular wl-copy/wl-paste (including screenshot copy) untouched.
  watcher = pkgs.wl-clipboard.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ../../../../patches/clipboard-watch.patch ];
  });
  python = pkgs.python3.withPackages (p: [ p.pillow ]);
  history = pkgs.writeShellApplication {
    name = "clipboard-history";
    runtimeInputs = with pkgs; [
      libnotify
      systemd
      wl-clipboard
      wofi
    ];
    runtimeEnv.HISTORY_STYLE = pkgs.writeText "clipboard.css" theme.wofiStyle;
    text = ''
      export HISTORY_COMMAND="$0"
      exec ${python}/bin/python3 -I ${../../scripts/clipboard-history.py} "$@"
    '';
  };
in
{
  home.packages = [ history ];

  # No Install section or restart policy. Only an explicit Start may subscribe.
  systemd.user.services.drew-clipboard = {
    Unit = {
      Description = "Temporary clipboard history";
      PartOf = [ "sway-session.target" ];
      Requisite = [ "sway-session.target" ];
      After = [ "sway-session.target" ];
    };
    Service = {
      Type = "notify";
      NotifyAccess = "all";
      ExecCondition = "${pkgs.util-linux}/bin/flock -n %t/drew-clipboard.lock ${pkgs.coreutils}/bin/true";
      ExecStart = "${watcher}/bin/wl-paste --watch ${history}/bin/clipboard-history store";
      # Also dismiss a picker if the watcher dies unexpectedly.
      ExecStopPost = "-${pkgs.systemd}/bin/systemctl --user --no-block stop drew-clipboard-picker.service";
      RuntimeDirectory = "drew-clipboard";
      RuntimeDirectoryMode = "0700";
      WorkingDirectory = "%t/drew-clipboard";
      UMask = "0077";
      LimitCORE = 0;
      CoredumpFilter = "0x0";
      TimeoutStartSec = "5s";
      TimeoutStopSec = "1s";
      StandardOutput = "null";
      StandardError = "null";
    };
  };
}
