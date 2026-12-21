{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/dbus-discovery.nix
    ../../modules/nixos/local-ai.nix
    ../../modules/nixos/whonix-kvm.nix
  ];

  networking.hostName = "x1c-g9";
  time.timeZone = "America/Denver";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";

  boot = {
    loader = {
      systemd-boot.enable = true;
      systemd-boot.configurationLimit = 5;
      efi.canTouchEfiVariables = true;
      timeout = 5;
    };
  };

  nixpkgs.config.allowUnfree = true;

  networking = {
    useNetworkd = true;
    wireless.iwd.enable = true;
    firewall = {
      enable = true;
      allowedTCPPorts = [ ];
    };
  };

  programs.ssh.systemd-ssh-proxy.enable = false;

  services = {
    openssh.enable = false;

    fstrim.enable = true;
    fwupd.enable = true;
    gnome.gcr-ssh-agent.enable = false;
    gnome.gnome-keyring.enable = true;
    libinput.enable = true;
    resolved.enable = true;
    tailscale = {
      enable = true;
      extraSetFlags = [
        "--accept-dns=true"
        "--accept-routes=true"
        "--operator=drew"
      ];
      openFirewall = true;
      useRoutingFeatures = "client";
    };
    tlp = {
      enable = true;
      settings = {
        # Follow the charger even after a manual profile change.
        TLP_AUTO_SWITCH = 1;
        TLP_PROFILE_AC = "PRF";
        TLP_PROFILE_BAT = "BAL";

        PLATFORM_PROFILE_ON_AC = "performance";
        PLATFORM_PROFILE_ON_BAT = "balanced";
        CPU_ENERGY_PERF_POLICY_ON_AC = "balance_performance";
        CPU_ENERGY_PERF_POLICY_ON_BAT = "balance_power";
        CPU_BOOST_ON_AC = 1;
        CPU_BOOST_ON_BAT = 1;

        # ThinkPad charging defaults with the start threshold disabled.
        START_CHARGE_THRESH_BAT0 = 0;
        STOP_CHARGE_THRESH_BAT0 = 100;
      };
    };
    udisks2.enable = true;

    logind.settings.Login = {
      HandleLidSwitchDocked = "ignore";
      HandleLidSwitchExternalPower = "ignore";
    };

    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      extraConfig.pipewire-pulse."90-obs-bus" = {
        "pulse.cmd" = [
          {
            cmd = "load-module";
            args = "module-null-sink sink_name=obs_bus sink_properties='device.description=\"OBS Bus\"'";
          }
          {
            cmd = "load-module";
            args = "module-remap-source source_name=obs_mic master=obs_bus.monitor source_properties='device.description=\"OBS Mic\"'";
          }
        ];
      };
    };

    getty = {
      autologinUser = "drew";
      autologinOnce = true;
    };
  };

  security = {
    polkit.enable = true;
    rtkit.enable = true;
    sudo.wheelNeedsPassword = true;
  };

  boot.kernel.sysctl."net.ipv4.ip_unprivileged_port_start" = 80;

  users = {
    mutableUsers = false;
    users.drew = {
      isNormalUser = true;
      description = "Workstation user";
      uid = 1000;
      linger = true;
      extraGroups = [
        "kvm"
        "podman"
        "video"
        "wheel"
      ];
      hashedPasswordFile = "/persist/secrets/users/drew/password";
      shell = pkgs.fish;
    };
  };

  virtualisation = {
    containers.enable = true;
    podman = {
      enable = true;
      defaultNetwork.settings.dns_enabled = true;
    };
  };

  # Use Mako's packaged D-Bus service after Sway imports the Wayland environment.
  systemd.user.targets.sway-session.wants = [ "mako.service" ];

  systemd.network = {
    enable = true;
    networks."25-wireless" = {
      matchConfig.Type = "wlan";
      networkConfig = {
        DHCP = "yes";
        IPv6AcceptRA = true;
      };
    };
  };

  programs = {
    obs-studio = {
      enable = true;
      enableVirtualCamera = true;
    };
    chromium = {
      enable = true;
      extraOpts = {
        ClearBrowsingDataOnExitList = [ ];
        DefaultCookiesSetting = 1;
      };
    };
    dconf.enable = true;
    firefox.enable = true;
    git.enable = true;
    nh = {
      enable = true;
      flake = "/home/drew/code/personal/nix-config";
    };
    nix-ld = {
      enable = true;
      libraries = with pkgs; [
        glibc
        stdenv.cc.cc
      ];
    };
    ssh.startAgent = true;
    sway = {
      enable = true;
      extraOptions = [ "--unsupported-gpu" ];
      wrapperFeatures.gtk = true;
      extraPackages = with pkgs; [
        grim
        mako
        slurp
        swayidle
        swaylock-effects
        wl-clipboard
        wofi
        xwayland
      ];
    };
    fish.enable = true;
  };

  xdg.portal = {
    enable = true;
    # The portal has its own PATH. Keep window titles out of Wofi's markup and history.
    wlr.settings.screencast = {
      chooser_type = "dmenu";
      chooser_cmd = "${lib.getExe pkgs.wofi} --dmenu --conf /dev/null --cache-file /dev/null --no-custom-entry --prompt 'Share a screen or window'";
    };

    # Sway already registers GTK and wlr.
    config = {
      common = {
        default = [
          "wlr"
          "gtk"
        ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
        "org.freedesktop.impl.portal.Settings" = "gtk";
      };
      sway."org.freedesktop.impl.portal.Settings" = "gtk";
    };
  };

  # Linux 6.18 lacks the PIDFD coredump metadata required by systemd-coredumpd.
  # Keep the pipe handler and its socket. Let other kernels use the upstream probe.
  systemd.services.systemd-coredumpd.wantedBy = lib.mkIf (
    lib.versions.majorMinor config.boot.kernelPackages.kernel.version == "6.18"
  ) (lib.mkForce [ ]);

  systemd.coredump.settings.Coredump = {
    Storage = "none";
    ProcessSizeMax = 0;
  };

  fonts.packages = with pkgs; [
    font-awesome
    inconsolata
    nerd-fonts.symbols-only
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
  ];

  nix = {
    package = pkgs.nixVersions.latest;
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  environment.systemPackages = with pkgs; [
    _7zz
    alsa-utils
    aria2
    autoconf
    automake
    bind
    binutils
    bison
    curl
    dnsmasq
    efibootmgr
    fakeroot
    file
    flex
    fuse-overlayfs
    gcc
    google-cloud-sdk
    htop
    httpie
    intel-gpu-tools
    iptables
    just
    m4
    gnumake
    man-db
    mitmproxy
    mold
    ncdu
    nmap
    netcat-openbsd
    openssh
    opentofu
    patch
    perl
    pipewire.jack
    pkg-config
    podman-compose
    python3Packages.openpyxl
    python3Packages.websocket-client
    ripgrep
    rsync
    sops
    sshpass
    strace
    texinfo
    tmux
    traceroute
    tree-sitter
    unzip
    vulkan-tools
    wget
    whois
    wimlib
    zip
    zsa-udev-rules
  ];

  services.udev.packages = with pkgs; [
    zsa-udev-rules
  ];

  system.stateVersion = "25.11";
}
