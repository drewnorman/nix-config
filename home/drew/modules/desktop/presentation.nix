{ pkgs, ... }:

let
  python = pkgs.python3.withPackages (p: [ p.pygobject3 ]);
  presentation = pkgs.writeShellApplication {
    name = "presentation-mode";
    runtimeInputs = [ pkgs.systemd ];
    text = ''
      exec ${python}/bin/python3 -I ${../../scripts/presentation.py} "$@"
    '';
  };
in
{
  home.packages = [ presentation ];

  # Start only on explicit request. AGS may restart independently of this unit.
  systemd.user.services.drew-presentation = {
    Unit = {
      Description = "Presentation mode";
      PartOf = [ "sway-session.target" ];
      Requisite = [ "sway-session.target" ];
      After = [ "sway-session.target" ];
    };
    Service = {
      Type = "notify";
      ExecStart = "${presentation}/bin/presentation-mode run";
      ExecStopPost = "${presentation}/bin/presentation-mode cleanup";
      KillMode = "mixed";
      UMask = "0077";
      TimeoutStartSec = "25s";
      TimeoutStopSec = "25s";
    };
  };
}
