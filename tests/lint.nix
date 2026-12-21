{ pkgs, drew }:

let
  inherit (drew.programs) ags;
  # Use store paths for the JS libraries, not Home Manager's mutable user links.
  cli = ags.package.override { inherit (ags) extraPackages; };
  generator = pkgs.importNpmLock.buildNodeModules {
    inherit (pkgs) nodejs;
    npmRoot = ../tools/ags;
  };
  types = pkgs.runCommand "ags-gtk-types" { nativeBuildInputs = [ cli ]; } ''
    export HOME="$TMPDIR" npm_config_offline=true
    ln -s ${generator}/node_modules node_modules
    mkdir "$out"
    ags types '{Astal*,GUdev*}' --update --directory "$out" > types.log || { tail -c 500 types.log; exit 1; }
    test -s "$out/@girs/astal-4.0.d.ts"
    test -s "$out/@girs/gudev-1.0.d.ts"
  '';
in
pkgs.runCommand "workstation-lint"
  {
    nativeBuildInputs = with pkgs; [
      deadnix
      statix
      shellcheck
      jq
      gawk
      gitMinimal
      util-linux
      python3
      typescript
      nodejs
      sway-unwrapped
      fish
      lua5_1
    ];
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    cd ${../.}
    deadnix --fail .
    statix check .
    shellcheck modules/nixos/*.sh home/drew/scripts/*.sh scripts/*.sh tests/*.sh tests/ags/*.sh .githooks/commit-msg
    bash tests/update-system.sh
    python3 -B tests/persistence-audit.py
    python3 -B tests/workstation-doctor.py
    bash tests/desktop-helpers.sh
    tsc --noCheck --module commonjs --target es2023 --esModuleInterop --rootDir . --outDir "$TMPDIR/logic" tests/ags/logic.ts
    node "$TMPDIR/logic/tests/ags/logic.js"
    fish --no-config --no-execute home/drew/config/fish/session.fish
    bash tests/sway-login.sh
    find home/drew/nvim -name '*.lua' -exec luac -p {} +

    export HOME="$TMPDIR/home" XDG_RUNTIME_DIR="$TMPDIR/runtime"
    mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR"
    ln -s ${drew.home.activationPackage}/home-files/.config "$HOME/.config"
    ln -s ${drew.home.activationPackage}/home-files/.local "$HOME/.local"
    WLR_BACKENDS=headless WLR_RENDERER=pixman sway -C -c "$HOME/.config/sway/config" > "$TMPDIR/sway.log" 2>&1 || {
      cat "$TMPDIR/sway.log"
      exit 1
    }
    if grep -F '[ERROR]' "$TMPDIR/sway.log"; then exit 1; fi

    cp -rL ${ags.configDir} "$TMPDIR/ags"
    cd "$TMPDIR/ags"
    chmod u+w .
    ln -s ${types}/{node_modules,@girs,tsconfig.json,env.d.ts} .
    # AGS and Gnim ship TypeScript source. Keep their own internal diagnostics
    # out of the application check, while retaining their public types.
    if ! tsc --noEmit --target es2023 --skipLibCheck --preserveSymlinks --pretty false > diagnostics; then
      grep -q '^node_modules/' diagnostics || { cat diagnostics; exit 1; }
      if grep -E '^[^ ]' diagnostics | grep -v '^node_modules/'; then exit 1; fi
    fi
    touch "$out"
  ''
