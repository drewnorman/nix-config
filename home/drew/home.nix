{
  imports = [
    ./modules/codex-desktop.nix
    ./modules/containers.nix
    ./modules/desktop
    ./modules/development.nix
    ./modules/electronics.nix
    ./modules/git.nix
    ./modules/neovim.nix
    ./modules/packages.nix
    ./modules/persistence.nix
    ./modules/shell.nix
    ./modules/ssh.nix
  ];

  home = {
    username = "drew";
    homeDirectory = "/home/drew";
    stateVersion = "25.11";
  };

  programs.home-manager.enable = true;
}
