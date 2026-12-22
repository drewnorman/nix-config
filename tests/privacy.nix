{ pkgs }:

pkgs.runCommand "privacy-checks"
  {
    nativeBuildInputs = [
      pkgs.gitMinimal
      pkgs.gitleaks
      (pkgs.python3.withPackages (p: [ p.pyyaml ]))
    ];
  }
  ''
    python3 -I ${./privacy.py} ${../scripts/check-privacy.py}
    touch "$out"
  ''
