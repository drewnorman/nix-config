{ pkgs }:

let
  check =
    variant:
    let
      theme = import ../home/drew/themes.nix { inherit variant; };
      tmux = pkgs.writeText "tmux-${variant}.conf" (
        builtins.replaceStrings [ "/usr/bin/fish" ] [ "${pkgs.fish}/bin/fish" ] (
          builtins.readFile ../home/drew/config/tmux/tmux.conf
        )
        + "\n"
        + theme.tmuxTheme
      );
      yazi = pkgs.writeText "yazi-${variant}.toml" theme.yaziTheme;
    in
    assert theme.variant == variant;
    assert pkgs.lib.assertMsg (
      !(pkgs.lib.hasInfix "!important" theme.wofiStyle)
    ) "Wofi uses GTK CSS, which rejects !important declarations";
    assert builtins.all (text: builtins.stringLength text > 0) [
      theme.wofiStyle
      theme.agsStyle
      theme.makoConfig
    ];
    ''
      python -c 'import tomllib,sys; assert tomllib.load(open(sys.argv[1],"rb"))["app"]["overall"]["bg"] == sys.argv[2]' ${yazi} '${theme.background}'
      tmux -S "$TMPDIR/${variant}" -f ${tmux} new-session -d 'sleep 20'
      test "$(tmux -S "$TMPDIR/${variant}" show -gv pane-active-border-style)" = 'fg=${theme.accent}'
      tmux -S "$TMPDIR/${variant}" kill-server
    '';
in
pkgs.runCommand "desktop-themes"
  {
    nativeBuildInputs = [
      pkgs.python3
      pkgs.tmux
    ];
  }
  ''
    export HOME="$TMPDIR" TERM=xterm-256color SHELL=${pkgs.bash}/bin/bash
    ${check "light"}
    ${check "dark"}
    touch "$out"
  ''
