{
  config,
  displayLayout,
  lib,
  pkgs,
  ...
}:
let
  inherit (config) sops;
  laptop = builtins.elemAt displayLayout 0;
  center = builtins.elemAt displayLayout 1;
  right = builtins.elemAt displayLayout 2;
  external = [
    center
    right
  ];
  secretName = d: "display-${d.serialKey}";
  identifier =
    d: if d ? serialKey then "${d.makeModel} ${sops.placeholder.${secretName d}}" else d.name;

  # Profile commands are asynchronous. After taking the lock, always follow
  # the current profile, even if an earlier callback was delayed.
  wallpaper = pkgs.writeShellApplication {
    name = "display-wallpaper";
    runtimeInputs = with pkgs; [
      kanshi
      sway-unwrapped
      coreutils
      util-linux
    ];
    text = ''
      exec 9>"$XDG_RUNTIME_DIR/display-wallpaper.lock"
      flock 9
      compact="$XDG_RUNTIME_DIR/display-wallpaper-compact"
      case "$(kanshictl status)" in
        *"Current profile: displayport"*)
          slice=${center.name}
          : > "$compact"
          ;;
        *"Current profile: desk"*)
          # Sway already loads the full panorama on login and reload.
          [[ -f $compact ]] || exit 0
          slice=${right.name}
          ;;
        *) exit 0 ;;
      esac
      # Sway expands the private identifier and current theme, not the shell.
      # shellcheck disable=SC2016
      swaymsg -q 'output "$display_right" bg "$panorama/'"$slice"'.jpg" fill'
      if [[ $slice == ${right.name} ]]; then rm -f "$compact"; fi
    '';
  };
  # Compact by using the corresponding full-desk slot for each present head.
  profile =
    name: displays:
    let
      line =
        index: d:
        let
          slot = builtins.elemAt displayLayout index;
        in
        ''output "${identifier d}" enable mode ${toString d.width}x${toString d.height} position ${toString slot.x},${toString slot.y} scale 1'';
    in
    lib.concatLines (
      [ "profile ${name} {" ]
      ++ lib.imap0 line displays
      ++ lib.optional (builtins.elem right displays) "  exec ${lib.getExe wallpaper}"
      ++ [ "}" ]
    );
  private = content: {
    inherit content;
    owner = "drew";
    mode = "0400";
  };
in
{
  assertions = [
    {
      assertion =
        lib.allUnique (map secretName external)
        && laptop.x == 0
        && center.x == laptop.width
        && right.x == center.x + center.width
        && center.width == right.width
        && center.height == right.height
        && lib.all (d: d.y == 0) displayLayout;
      message = "Display profiles require distinct LG identities and contiguous, interchangeable external slots.";
    }
  ];

  # Follow the host's existing bootstrap path without a machine identity.
  sops = lib.mkIf (builtins.pathExists ../../secrets/x1c-g9.yaml) {
    secrets = lib.listToAttrs (
      map (
        d:
        lib.nameValuePair (secretName d) {
          sopsFile = ../../secrets/x1c-g9-displays.yaml;
          key = d.serialKey;
        }
      ) external
    );
    templates = {
      "display-ids.conf" = private (
        lib.concatMapStrings (d: "set $display_${d.serialKey} ${identifier d}\n") external
      );
      "display-profiles.conf" = private (
        profile "desk" displayLayout
        + profile "hdmi" [
          laptop
          center
        ]
        + profile "displayport" [
          laptop
          right
        ]
        + profile "mobile" [ laptop ]
      );
    };
  };
}
