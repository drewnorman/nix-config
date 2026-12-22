{ pkgs, drew }:

let
  swayConfig = drew.xdg.configFile."sway/config".source;
  launcher = pkgs.lib.findFirst (
    p: p.name == "project-launcher"
  ) (throw "Missing launcher") drew.home.packages;
in
pkgs.runCommand "project-launcher-test"
  {
    nativeBuildInputs = with pkgs; [
      launcher
      bash
      direnv
      fish
      gitMinimal
      jq
      procps
      python3
      sway-unwrapped
      tmux
      wtype
      zoxide
    ];
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    python3 -I ${./project-launcher.py} ${../home/drew/scripts/project-launcher.py} ${../home/drew/config/fish/session.fish}

    export HOME="$TMPDIR" XDG_RUNTIME_DIR="$TMPDIR" TMUX_TMPDIR="$TMPDIR" SHELL=${pkgs.fish}/bin/fish
    export LIBGL_ALWAYS_SOFTWARE=1 __EGL_VENDOR_LIBRARY_DIRS=${pkgs.mesa}/share/glvnd/egl_vendor.d
    mkdir -p .config/{fish,tmux,workstation} code/personal/alpha/.git code/work/client/beta/.git
    printf '%s\n' personal work > .config/workstation/project-roots
    cp ${../home/drew/config/fish/session.fish} .config/fish/config.fish
    cp ${drew.xdg.configFile."tmux/tmux.conf".source} .config/tmux/tmux.conf
    grep -E '^set \$mod |project-launcher|drew-project-picker' ${swayConfig} > sway.conf
    # Preserve the real key definitions but never invoke screenshot tools.
    sed -nE 's/^(bindsym .*Shift\+p\+([arc])) exec screenshot .*/\1 exec touch chord-\2/p' ${swayConfig} >> sway.conf
    sed -nE 's/^(bindsym .*Print) exec screenshot ([a-z]+)$/\1 exec touch chord-\2/p' ${swayConfig} >> sway.conf
    bash ${./project-windows.sh}
    touch "$out"
  ''
