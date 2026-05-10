{ pkgs, ... }:

{
  home = {
    username = "drew";
    homeDirectory = "/home/drew";
    stateVersion = "25.11";
    packages = with pkgs; [
      bat
      eza
      fd
      fzf
      jq
      lazygit
      nodejs
      ripgrep
      php
      phpPackages.composer
      yazi
      zoxide
    ];
  };

  programs.neovim = {
    enable = true;
    withPython3 = false;
    withRuby = false;
  };

  xdg.configFile."nvim/init.lua".source = ./nvim/init.lua;
  xdg.configFile."nvim/lua".source = ./nvim/lua;

  programs.home-manager.enable = true;

  programs.git = {
    enable = true;
    settings = {
      user.name = "Example User";
      user.email = "personal@example.org";
      init.defaultBranch = "master";
    };
  };

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    enableCompletion = true;
    syntaxHighlighting.enable = true;
    shellAliases = {
      e = "nvim";
      ls = "eza";
      lsa = "eza -la";
      q = "exit";
    };
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };
}
