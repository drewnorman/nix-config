{
  description = "NixOS and Home Manager workstation configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-desktop.url = "github:patrickjaja/claude-desktop-extra";
    codex-desktop-linux.url = "github:ilysenko/codex-desktop-linux";

    astal = {
      url = "github:aylur/astal";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ags = {
      url = "github:aylur/ags";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.astal.follows = "astal";
    };

    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    sops-nix = {
      url = "git+https://github.com/Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-wrapper-modules = {
      url = "git+https://github.com/BirdeeHub/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      impermanence,
      sops-nix,
      ...
    }:
    let
      system = "x86_64-linux";
      workstation = inputs.self.nixosConfigurations.x1c-g9;
      inherit (workstation) pkgs;
      drew = workstation.config.home-manager.users.drew;
      inherit (drew) home;
      treefmt = inputs.treefmt-nix.lib.evalModule pkgs ./treefmt.nix;
      displayLayout = import ./hosts/x1c-g9/displays.nix;
      homeManagerConfig = {
        home-manager.useGlobalPkgs = true;
        home-manager.useUserPackages = true;
        home-manager.extraSpecialArgs = {
          inherit inputs displayLayout;
        };
        home-manager.users.drew = import ./home/drew/home.nix;
      };
    in
    {
      nixosConfigurations = {
        x1c-g9 = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = { inherit inputs displayLayout; };
          modules = [
            ./hosts/x1c-g9/configuration.nix
            ./hosts/x1c-g9/display-profiles.nix
            ./hosts/x1c-g9/workstation-secrets.nix
            ./modules/nixos/btrfs-impermanence.nix
            ./modules/nixos/yubikey-sops.nix
            impermanence.nixosModules.impermanence
            home-manager.nixosModules.home-manager
            sops-nix.nixosModules.sops
            homeManagerConfig
          ];
        };
      };

      packages.${system}.check-desktop = import ./tests/ags-desktop.nix {
        inherit pkgs drew;
        pipewireConfig = workstation.config.environment.etc.pipewire.source;
      };

      checks.${system} = {
        formatting = treefmt.config.build.check inputs.self;
        lint = import ./tests/lint.nix { inherit pkgs drew; };
        project-launcher = import ./tests/project-launcher.nix { inherit pkgs drew; };
        private-identities = import ./tests/private-identities.nix { inherit pkgs drew; };
        privacy = import ./tests/privacy.nix { inherit pkgs; };
        sway-controls = import ./tests/sway-controls.nix { inherit pkgs drew; };
        screenshots = import ./tests/screenshots.nix { inherit pkgs drew; };
        clipboard-history = import ./tests/clipboard-history.nix { inherit pkgs drew; };
        neovim = import ./tests/neovim.nix { inherit pkgs drew; };
        wordpress-shell = import ./tests/wordpress-shell.nix {
          inherit pkgs;
          inherit (inputs.self.devShells.${system}) wordpress;
        };
        btrfs-rollback = import ./tests/btrfs-rollback.nix { inherit pkgs impermanence; };
        traefik-routes = import ./tests/traefik-routes.nix { inherit pkgs drew; };
        mako-themes = import ./tests/mako-themes.nix { inherit pkgs; };
        desktop-themes = import ./tests/desktop-themes.nix { inherit pkgs; };
        application-persistence = import ./tests/application-persistence.nix {
          inherit pkgs home;
        };
        firefox-profiles = import ./tests/firefox-profiles.nix {
          inherit pkgs home;
        };
      }
      // nixpkgs.lib.optionalAttrs drew.services.kanshi.enable {
        display-profiles = import ./tests/display-profiles.nix {
          inherit pkgs drew;
          inherit (workstation.config) sops;
        };
      };

      devShells.${system} = import ./development-shells.nix {
        inherit pkgs;
      };

      formatter.${system} = treefmt.config.build.wrapper;
    };
}
