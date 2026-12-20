{ pkgs, ... }:

{
  home.packages = with pkgs; [
    bat
    bitwarden-cli
    blender
    brightnessctl
    calibre
    eza
    fd
    filezilla
    foliate
    fzf
    gh
    jq
    lazygit
    notmuch
    ripgrep
    pandoc
    taskwarrior3
    yazi
    zoxide
    imv
  ];

  home.persistence."/persist" = {
    directories = [
      ".config/blender"
      ".config/Bitwarden CLI"
      ".config/calibre"
      ".config/filezilla"
      ".local/share/Bitwarden CLI"
      ".local/share/calibre"
      ".task"
    ];
    files = [
      ".notmuch-config"
      ".taskrc"
    ];
  };
}
