{ pkgs, ... }:

{
  home.packages = with pkgs; [
    bitwarden-cli
    blender
    brightnessctl
    calibre
    exif
    fd
    filezilla
    foliate
    graphicsmagick
    imv
    jq
    lftp
    mpv
    notmuch
    pandoc
    pass
    taskwarrior3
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
