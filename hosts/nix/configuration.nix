{ modulesPath, pkgs, ... }:

{
  imports = [
    "${modulesPath}/virtualisation/proxmox-lxc.nix"
  ];

  networking.hostName = "example-host";
  networking.domain = "example.org";
  networking.fqdn = "example-host.example.org";
  networking.nameservers = [
    "192.0.2.53"
    "1.1.1.1"
  ];

  time.timeZone = "America/Denver";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };

  users.mutableUsers = false;
  users.users.drew = {
    isNormalUser = true;
    description = "Workstation user";
    extraGroups = [
      "wheel"
    ];
  };

  security.sudo.wheelNeedsPassword = false;

  nix = {
    package = pkgs.nixVersions.latest;
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [
        "root"
        "@wheel"
      ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  environment.systemPackages = with pkgs; [
    curl
    git
    htop
    neovim
    ripgrep
    tmux
    unzip
    wget
  ];

  programs.zsh.enable = true;
  users.users.drew.shell = pkgs.zsh;

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 22 ];
  };

  system.stateVersion = "25.11";
}
