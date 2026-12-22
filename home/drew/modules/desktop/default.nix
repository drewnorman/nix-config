{ config, lib, ... }:

let
  hiddenDesktopEntry = name: ''
    [Desktop Entry]
    Type=Application
    Name=${name}
    Hidden=true
  '';

in
{
  imports = [
    ./ags.nix
    ./audio.nix
    ./browsers.nix
    ./clipboard.nix
    ./displays.nix
    ./notifications.nix
    ./presentation.nix
    ./sway.nix
    ./theme.nix
  ];

  _module.args.theme = import ../../themes.nix { variant = import ../../theme-variant.nix; };
  home.file.".gnupg/scdaemon.conf".text = ''
    disable-ccid
  '';

  services.gnome-keyring = {
    enable = true;
    components = [ "secrets" ];
  };

  systemd.user.services.gnome-keyring.Service.ExecStart =
    lib.mkForce "/run/wrappers/bin/gnome-keyring-daemon --start --foreground --components=secrets";

  xdg = {
    enable = true;
    userDirs = {
      enable = true;
      createDirectories = false;
      setSessionVariables = true;
      documents = "${config.home.homeDirectory}/documents";
      download = "${config.home.homeDirectory}/downloads";
      pictures = "${config.home.homeDirectory}/pictures";
    };
  };
  xdg.configFile = {
    "htop/htoprc".source = ../../config/htop/htoprc;
  };
  xdg.dataFile = {
    "applications/htop.desktop".text = hiddenDesktopEntry "Htop";
    "applications/lftp.desktop".text = hiddenDesktopEntry "lftp";
    "applications/nvim.desktop".text = hiddenDesktopEntry "nvim";
    "applications/yazi.desktop".text = hiddenDesktopEntry "Yazi";
  };

  home.persistence."/persist" = {
    directories = [
      ".gnupg"
      ".local/share/gnupg"
      ".local/share/keyrings"
    ];
    files = [
      ".pam-gnupg"
    ];
  };
}
