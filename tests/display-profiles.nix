{
  pkgs,
  drew,
  sops,
}:
let
  inherit (drew.xdg) configFile;
  coordinates = [
    "gammastep-latitude"
    "gammastep-longitude"
  ];
  fixture = pkgs.writeText "display-templates.json" (
    builtins.toJSON {
      placeholderBySecretName = pkgs.lib.filterAttrs (
        k: _: pkgs.lib.hasPrefix "display-" k || builtins.elem k coordinates
      ) sops.placeholder;
      templates =
        map
          (
            name:
            let
              t = sops.templates.${name};
            in
            assert t.owner == "drew" && t.mode == "0400";
            {
              inherit name;
              inherit (t) file mode;
              path = "%r/secrets/rendered/${name}";
            }
          )
          [
            "display-ids.conf"
            "display-profiles.conf"
            "gammastep.ini"
          ];
      secrets =
        map
          (key: {
            inherit key;
            name = "display-${key}";
            path = "%r/secrets/display-${key}";
            format = "yaml";
            mode = "0400";
            sopsFile = "monitors.yaml";
          })
          [
            "center"
            "right"
          ]
        ++ map (
          name:
          let
            secret = sops.secrets.${name};
          in
          assert secret.owner == "root" && secret.mode == "0400";
          {
            inherit name;
            inherit (secret) key format mode;
            path = "%r/secrets/${name}";
            sopsFile = "monitors.yaml";
          }
        ) coordinates;
      userMode = true;
      ageKeyFile = "identity";
      symlinkPath = "%r/secrets";
      secretsMountPoint = "%r/secrets.d";
    }
  );
in
pkgs.runCommand "display-profiles-test"
  {
    nativeBuildInputs = [
      sops.package
    ]
    ++ (with pkgs; [
      age
      pkgs.sops
      alacritty
      dbus
      kanshi
      gammastep
      python3
      sway-unwrapped
      stdenv.cc
      wayland
      libxkbcommon
      pixman
      libdrm
      pkg-config
    ]);
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.inconsolata ]; };
  }
  ''
    cc -shared -fPIC -Wall -I${pkgs.wlroots_0_20}/include/wlroots-0.20 \
      $(pkg-config --cflags wayland-server xkbcommon pixman-1 libdrm) ${./display-heads.c} -o heads.so -ldl
    mkdir -m 700 home runtime
    ln -s ${pkgs.writeShellScript "record-wallpaper" ''echo "$@" > "$HOME/../wallpaper"''} record-wallpaper
    cp ${configFile."sway/config.local".source} layout
    cp ${configFile."sway/wallpapers.conf".source} backgrounds
    cp ${configFile."kanshi/config".source} kanshi.in
    ln -s ${builtins.head drew.systemd.user.services.kanshi.Service.ExecStart} start-kanshi
    test "$(readlink ${configFile."gammastep/config.ini".source})" = "${
      sops.templates."gammastep.ini".path
    }"
    cp ${fixture} manifest.json
    env -i PATH="$PATH" HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/runtime" \
      FONTCONFIG_FILE="$FONTCONFIG_FILE" LIBGL_ALWAYS_SOFTWARE=1 \
      __EGL_VENDOR_LIBRARY_DIRS=${pkgs.mesa}/share/glvnd/egl_vendor.d \
      dbus-run-session --config-file=${./ags/private.conf} -- \
      timeout 40 python3 -B ${./display-profiles.py}
    touch "$out"
  ''
