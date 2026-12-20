{
  inputs,
  pkgs,
  theme,
  ...
}:

{
  home.packages = with pkgs; [
    cabal-install
    claude-code
    inputs.claude-desktop.packages.${pkgs.stdenv.hostPlatform.system}.default
    codex
    haskellPackages.ghc
    hlint
    nodejs
    php
    phpPackages.composer
    yarn
  ];
  home.file.".claude/settings.json".text =
    builtins.toJSON {
      "$schema" = "https://json.schemastore.org/claude-code-settings.json";
      attribution.commit = "";
      includeCoAuthoredBy = false;
      theme = theme.variant;
    }
    + "\n";

  programs.direnv = {
    enable = true;
    enableFishIntegration = true;
    nix-direnv.enable = true;
  };

  home.persistence."/persist" = {
    directories = [
      ".cabal"
      ".cargo"
      ".claude"
      ".codex"
      ".config/Claude"
      ".config/gcloud"
      ".local/share/direnv"
      ".npm"
    ];
    files = [
      ".boto"
      ".claude.json"
      ".node_repl_history"
      ".npmrc"
      ".python_history"
      ".yarnrc"
    ];
  };
}
