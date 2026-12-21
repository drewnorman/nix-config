{ pkgs }:

pkgs.runCommand "project-launcher-test"
  {
    nativeBuildInputs = with pkgs; [
      gitMinimal
      python3
      zoxide
    ];
  }
  ''
    python3 -I ${./project-launcher.py} ${../home/drew/scripts/project-launcher.py}
    touch "$out"
  ''
