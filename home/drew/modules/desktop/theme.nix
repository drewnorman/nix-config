{
  config,
  pkgs,
  theme,
  ...
}:

let
  isDark = theme.variant == "dark";
  gtkColorScheme = if isDark then "prefer-dark" else "default";
  gtkThemeName = if isDark then "Adwaita-dark" else "Adwaita";
  gtkThemeEnv = if isDark then "Adwaita:dark" else "Adwaita";
  refreshThemeSession = pkgs.writeShellApplication {
    name = "drew-refresh-theme-session";
    runtimeInputs = with pkgs; [
      coreutils
      dbus
      glib
      sway
      systemd
      tmux
    ];
    text = ''
      set -u

      variant="${theme.variant}"
      theme_id="${theme.id}"
      theme_name="${theme.name}"
      refresh_signature="$variant:$theme_id:5"
      gtk_theme="${gtkThemeName}"
      gtk_color_scheme="${gtkColorScheme}"
      gtk_theme_env="${gtkThemeEnv}"

      export XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(${pkgs.coreutils}/bin/id -u)}"
      export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
      export DREW_THEME="$theme_id"
      export DREW_THEME_NAME="$theme_name"
      export DREW_THEME_VARIANT="$variant"
      export GTK_THEME="$gtk_theme_env"

      state_dir="$HOME/.local/state"
      state_file="$state_dir/drew-theme"
      session_state_file="$state_dir/drew-theme-session"
      old_variant=""
      old_refresh_signature=""

      if [ -r "$state_file" ]; then
        old_variant="$(${pkgs.coreutils}/bin/cat "$state_file" 2>/dev/null || true)"
      fi
      if [ -r "$session_state_file" ]; then
        old_refresh_signature="$(${pkgs.coreutils}/bin/cat "$session_state_file" 2>/dev/null || true)"
      elif [ -n "$old_variant" ]; then
        old_refresh_signature="$old_variant"
      fi

      ${pkgs.coreutils}/bin/mkdir -p "$state_dir"
      ${pkgs.coreutils}/bin/printf '%s\n' "$variant" > "$state_file"
      ${pkgs.coreutils}/bin/printf '%s\n' "$refresh_signature" > "$session_state_file"

      if [ -z "''${SWAYSOCK:-}" ]; then
        for candidate in "$XDG_RUNTIME_DIR"/sway-ipc.*.sock; do
          if [ -S "$candidate" ]; then
            export SWAYSOCK="$candidate"
            break
          fi
        done
      fi

      has_user_bus=0
      if [ -S "$XDG_RUNTIME_DIR/bus" ]; then
        has_user_bus=1
      fi

      has_sway=0
      if [ -n "''${SWAYSOCK:-}" ] && ${pkgs.sway}/bin/swaymsg -t get_version >/dev/null 2>&1; then
        has_sway=1
      fi

      if [ "$has_user_bus" -eq 1 ]; then
        ${pkgs.dbus}/bin/dbus-update-activation-environment --systemd \
          DREW_THEME DREW_THEME_NAME DREW_THEME_VARIANT GTK_THEME \
          XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE \
          WAYLAND_DISPLAY SWAYSOCK DISPLAY DBUS_SESSION_BUS_ADDRESS \
          >/dev/null 2>&1 || true

        ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface color-scheme "$gtk_color_scheme" >/dev/null 2>&1 || true
        ${pkgs.glib}/bin/gsettings set org.gnome.desktop.interface gtk-theme "$gtk_theme" >/dev/null 2>&1 || true
      fi

      if [ "$has_sway" -eq 1 ]; then
        ${pkgs.sway}/bin/swaymsg reload >/dev/null 2>&1 || true
        ${pkgs.sway}/bin/swaymsg exec "${pkgs.tmux}/bin/tmux source-file '$HOME/.config/tmux/tmux.conf'" >/dev/null 2>&1 || true
      fi

      if ${pkgs.tmux}/bin/tmux has-session >/dev/null 2>&1; then
        ${pkgs.tmux}/bin/tmux source-file "$HOME/.config/tmux/tmux.conf" >/dev/null 2>&1 || true
      fi

      if [ "$old_refresh_signature" = "$refresh_signature" ]; then
        exit 0
      fi

      user_systemctl() {
        if [ "$has_user_bus" -eq 1 ]; then
          ${pkgs.systemd}/bin/systemctl --user "$@" >/dev/null 2>&1 || true
        fi
      }

      user_systemctl try-restart ags.service
      user_systemctl try-restart xdg-desktop-portal.service
      user_systemctl try-restart xdg-desktop-portal-gtk.service
      user_systemctl try-restart xdg-desktop-portal-wlr.service
    '';
  };

in
{
  home.sessionVariables = {
    DREW_THEME = theme.id;
    DREW_THEME_NAME = theme.name;
    DREW_THEME_VARIANT = theme.variant;
    GTK_THEME = gtkThemeEnv;
  };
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

  home.activation.refreshThemeSession = config.lib.dag.entryAfter [ "linkGeneration" ] ''
    run ${refreshThemeSession}/bin/drew-refresh-theme-session
  '';

}
