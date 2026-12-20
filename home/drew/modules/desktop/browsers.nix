{ lib, theme, ... }:

let
  firefox = [ "firefox.desktop" ];
  webAssociations = lib.genAttrs [
    "application/x-extension-htm"
    "application/x-extension-html"
    "application/x-extension-shtml"
    "application/x-extension-xht"
    "application/x-extension-xhtml"
    "application/xhtml+xml"
    "text/html"
    "x-scheme-handler/chrome"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
  ] (_: firefox);
in
{
  imports = [
    (import ../firefox.nix {
      inherit lib;
      isDark = theme.variant == "dark";
    })
  ];
  programs.chromium.enable = true;

  xdg.mimeApps = {
    enable = true;
    associations.added = webAssociations // {
      "text/csv" = firefox;
    };
    defaultApplications = webAssociations // {
      "x-scheme-handler/claude" = [ "com.anthropic.Claude.desktop" ];
      "x-scheme-handler/claude-cli" = [ "claude-code-url-handler.desktop" ];
    };
  };

  home.persistence."/persist" = {
    directories = [
      ".config/chromium"
      ".cache/chromium"
      ".cache/mozilla"
      ".mozilla"
    ];
  };
}
