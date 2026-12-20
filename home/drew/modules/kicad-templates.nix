{ pkgs, ... }:

let
  inherit (pkgs.kicad.libraries) templates symbols footprints;
  # KiCad 10 references a design-block table even when no stock blocks ship.
  # Keep the package's real tables and let a future upstream table win.
  templateDir = pkgs.symlinkJoin {
    name = "kicad-templates";
    paths = map (pkg: "${pkg}/share/kicad/template") [
      templates
      footprints
      symbols
    ];
    postBuild = ''
      if [ ! -e "$out/design-block-lib-table" ]; then
        echo '(design_block_lib_table (version 7))' > "$out/design-block-lib-table"
      fi
      test -s "$out/sym-lib-table"
      test -s "$out/fp-lib-table"
      test -s "$out/design-block-lib-table"
    '';
  };
in
{
  home.sessionVariables.KICAD10_TEMPLATE_DIR = "${templateDir}";
}
