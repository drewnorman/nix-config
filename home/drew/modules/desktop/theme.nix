{
  config,
  pkgs,
  osConfig,
  theme,
  ...
}:

let
  isDark = theme.variant == "dark";
  gtkColorScheme = if isDark then "prefer-dark" else "default";
  gtkThemeName = if isDark then "Adwaita-dark" else "Adwaita";
  gtkThemeEnv = if isDark then "Adwaita:dark" else "Adwaita";
  sessionVariables = {
    DREW_THEME = theme.id;
    DREW_THEME_NAME = theme.name;
    DREW_THEME_VARIANT = theme.variant;
    GTK_THEME = gtkThemeEnv;
  };
  fingerprint = value: builtins.hashString "sha256" (builtins.toJSON value);
  refreshThemeSession = pkgs.writeShellApplication {
    name = "drew-refresh-theme-session";
    runtimeInputs = with pkgs; [
      coreutils
      dbus
      mako
      sway
      systemd
      tmux
    ];
    runtimeEnv = sessionVariables // {
      GTK_HASH = fingerprint sessionVariables;
      SWAY_HASH = fingerprint {
        config = builtins.readFile ../../config/sway/config;
        # Runtime include paths stay fixed when the template or ciphertext changes.
        displayTemplates = builtins.mapAttrs (_: t: toString t.file) (
          pkgs.lib.filterAttrs (name: _: pkgs.lib.hasPrefix "display-" name) osConfig.sops.templates
        );
        displaySecrets = builtins.mapAttrs (_: s: builtins.hashFile "sha256" s.sopsFile) (
          pkgs.lib.filterAttrs (name: _: pkgs.lib.hasPrefix "display-" name) osConfig.sops.secrets
        );
        layout = config.xdg.configFile."sway/config.local".text;
        wallpaper = config.xdg.configFile."sway/wallpapers.conf".text;
        slices = toString config.xdg.dataFile."wallpapers/${theme.id}".source;
      };
      TMUX_HASH = fingerprint config.programs.tmux.extraConfig;
      MAKO_HASH = fingerprint theme.makoConfig;
      AGS_HASH = fingerprint (toString config.programs.ags.configDir);
    };
    text = builtins.readFile ../../scripts/refresh-theme.sh;
  };
in
{
  home.sessionVariables = sessionVariables;
  systemd.user.sessionVariables = sessionVariables;

  home.pointerCursor = {
    enable = true;
    package = pkgs.vanilla-dmz;
    name = "DMZ-Black";
    size = 20;
    gtk.enable = true;
    x11.enable = true;
  };

  dconf = {
    enable = true;
    settings."org/gnome/desktop/interface" = {
      color-scheme = gtkColorScheme;
      gtk-theme = gtkThemeName;
    };
  };

  gtk = {
    enable = true;
    theme = {
      name = gtkThemeName;
      package = pkgs.gnome-themes-extra;
    };
    gtk3.extraConfig.gtk-application-prefer-dark-theme = isDark;
    gtk4.theme = null;
    gtk4.extraConfig.gtk-application-prefer-dark-theme = isDark;
  };

  home.activation.refreshThemeSession =
    config.lib.dag.entryAfter [ "linkGeneration" "dconfSettings" "reloadSystemd" ]
      ''
        run ${refreshThemeSession}/bin/drew-refresh-theme-session
      '';

}
