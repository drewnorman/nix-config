{
  lib,
  pkgs,
  displayLayout,
}:

let
  inherit (lib) concatMapStringsSep;
  right = output: output.x + output.width;
  bottom = output: output.y + output.height;
  extent = edge: toString (lib.foldl' lib.max 0 (map edge displayLayout));
  canvas = "${extent right}x${extent bottom}";
  fallback = ../../assets/wallpapers/white.jpg;

  crop =
    output:
    let
      size = "${toString output.width}x${toString output.height}";
      offset = "+${toString output.x}+${toString output.y}";
    in
    ''magick "$TMPDIR/canvas.jpg" -crop ${size}${offset} "$out/${output.name}.jpg"'';

  filesFor =
    variant:
    let
      palette = (import ../../themes/papercolor.nix).${variant};
      path = ../../assets/wallpapers + "/${palette.wallpaper}";
      source = if builtins.pathExists path then path else fallback;
      fit =
        if variant == "light" then
          "-resize ${canvas}^ -gravity center"
        else
          "-resize ${canvas} -background black -gravity north";
      slices = pkgs.runCommand "${palette.id}-slices" { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
        mkdir "$out"
        magick "${source}" ${fit} -extent ${canvas} \
          -fill ${palette.wallpaperColorize.color} -colorize ${toString palette.wallpaperColorize.amount}% \
          "$TMPDIR/canvas.jpg"
        ${concatMapStringsSep "\n" crop displayLayout}
      '';
    in
    {
      "wallpapers/${palette.wallpaper}".source = source;
      "wallpapers/${palette.id}".source = slices;
    };
in
{ "wallpapers/white.jpg".source = fallback; } // filesFor "light" // filesFor "dark"
