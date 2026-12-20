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
}
