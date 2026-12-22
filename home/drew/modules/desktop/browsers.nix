{
  config,
  lib,
  osConfig,
  pkgs,
  theme,
  ...
}:

let
  inherit (osConfig.sops) secrets;
  profiles = mode: ''
    ${pkgs.python3}/bin/python3 -I ${../../scripts/firefox-profiles.py} ${mode} "$newGenPath/home-files" \
      ${lib.escapeShellArg secrets.firefox-personal-directory.path} \
      ${lib.escapeShellArg secrets.firefox-work-directory.path}
  '';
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
  # Check both destinations before Home Manager retires the old per-profile links.
  # A bootstrap without the workstation secrets leaves Firefox untouched.
  home.activation =
    lib.mkIf (secrets ? firefox-personal-directory && secrets ? firefox-work-directory)
      {
        checkFirefoxProfiles = config.lib.dag.entryBefore [ "writeBoundary" ] (profiles "check");
        linkFirefoxProfiles = config.lib.dag.entryAfter [ "linkGeneration" ] ("run " + profiles "link");
      };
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
