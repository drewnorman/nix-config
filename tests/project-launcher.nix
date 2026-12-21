{ pkgs }:

pkgs.runCommand "project-launcher-test"
  {
    nativeBuildInputs = with pkgs; [
      bash
      direnv
      fish
      gitMinimal
      python3
      tmux
      zoxide
    ];
  }
  ''
    python3 -I ${./project-launcher.py} ${../home/drew/scripts/project-launcher.py} ${../home/drew/config/fish/session.fish}
    touch "$out"
  ''
