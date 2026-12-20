{
  lib,
  pkgs,
  theme,
  ...
}:

{
  programs.alacritty = {
    enable = true;
    settings = {
      colors = theme.alacrittyColors;
      font = {
        size = 11;
        bold = {
          family = "Inconsolata Medium";
          style = "Bold";
        };
        bold_italic = {
          family = "Inconsolata Medium";
          style = "Bold Italic";
        };
        italic = {
          family = "Inconsolata Medium";
          style = "Italic";
        };
        normal = {
          family = "Inconsolata Medium";
          style = "Regular";
        };
      };
      window = {
        decorations = "none";
        opacity = theme.alacrittyOpacity;
        padding = {
          x = 8;
          y = 8;
        };
      };
    };
  };
  programs.fish = {
    enable = true;
    shellAliases = {
      e = "nvim";
    };
    # Keep completion and prompt setup before login startup, with direnv last.
    interactiveShellInit = lib.mkOrder 1100 ''
      set -g fish_greeting
      set -x GPG_TTY (tty)

      bind tab accept-autosuggestion or complete

      if test -f $__fish_config_dir/local.fish
        source $__fish_config_dir/local.fish
      end

      if status --is-login; and test (tty) = /dev/tty1; and test -z "$WAYLAND_DISPLAY"; and test -z "$DISPLAY"
        set -l systemd_jobs (${pkgs.systemd}/bin/systemctl list-jobs --no-legend 2>/dev/null)
        if not string match -qr '(^|[[:space:]])(shutdown|poweroff|reboot|halt|kexec)\.target[[:space:]]+start([[:space:]]|$)' -- $systemd_jobs
          ${pkgs.coreutils}/bin/sleep 5
          exec ${pkgs.systemd}/bin/systemd-cat -t sway sway
        end
      end

      if test -z "$TMUX"
        tmux new-session -A -s default
      end
    '';
  };

  programs.starship = {
    enable = true;
    settings = {
      format = "$directory$git_branch$git_status\n$character";
      right_format = "$status$cmd_duration$jobs$direnv$aws$gcloud$kubernetes$docker_context$nix_shell$package$nodejs$python$rust$golang$time";

      character = {
        success_symbol = "[>](green)";
        error_symbol = "[>](red)";
        vimcmd_symbol = "[<](green)";
        vimcmd_replace_one_symbol = "[>](purple)";
        vimcmd_replace_symbol = "[>](purple)";
        vimcmd_visual_symbol = "[>](yellow)";
      };

      git_branch = {
        format = "on [$branch(:$remote_branch)]($style) ";
        style = "purple";
      };

      git_status = {
        format = "([$all_status$ahead_behind]($style) )";
        style = "red";
        conflicted = "~";
        ahead = "⇡\${count}";
        behind = "⇣\${count}";
        diverged = "⇕⇡\${ahead_count}⇣\${behind_count}";
        stashed = "*";
        staged = "+";
        modified = "!";
        renamed = ">";
        deleted = "x";
        untracked = "?";
      };

      status = {
        disabled = false;
        format = "[$status]($style) ";
      };

      cmd_duration = {
        min_time = 3000;
        format = "took [$duration]($style) ";
      };

      time = {
        disabled = false;
        format = "at [$time]($style) ";
        time_format = "%T";
      };
    };
  };

  programs.tmux = {
    enable = true;
    extraConfig =
      builtins.replaceStrings [ "/usr/bin/fish" ] [ "${pkgs.fish}/bin/fish" ] (
        builtins.readFile ../config/tmux/tmux.conf
      )
      + "\n"
      + theme.tmuxTheme;
  };

  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.bat = {
    enable = true;
    config.theme = "base16";
  };

  programs.eza = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
  };

  programs.yazi = {
    enable = true;
    enableFishIntegration = true;
    shellWrapperName = "yy";
  };
  xdg.configFile = {
    "yazi/keymap.toml".source = ../config/yazi/keymap.toml;
    "yazi/theme.toml".text = theme.yaziTheme;
    "yazi/yazi.toml".source = ../config/yazi/yazi.toml;
  };

  home.persistence."/persist" = {
    directories = [
      ".local/share/fish"
      ".local/share/zoxide"
    ];
    files = [
      ".bash_history"
      ".config/fish/local.fish"
      ".z"
    ];
  };
}
