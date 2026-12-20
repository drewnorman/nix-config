{ lib, pkgs, ... }:

let
  inherit (pkgs.kicad.libraries) symbols footprints packages3d;
  libraryPaths = {
    SYMBOL_DIR = "${symbols}/share/kicad/symbols";
    FOOTPRINT_DIR = "${footprints}/share/kicad/footprints";
  };
  versionedPaths = libraryPaths // {
    "3DMODEL_DIR" = "${packages3d}/share/kicad/3dmodels";
  };
  variablesFor = version: lib.mapAttrs' (name: lib.nameValuePair "KICAD${toString version}_${name}");
in
{
  imports = [ ./kicad-templates.nix ];

  home.sessionVariables =
    variablesFor "" libraryPaths
    // lib.mergeAttrsList (map (version: variablesFor version versionedPaths) (lib.range 6 10));

  home.packages = with pkgs; [
    freecad
    kicad
    ngspice
  ];

  home.persistence."/persist" = {
    directories = [
      ".config/FreeCAD"
      ".config/OpenSCAD"
      ".config/kicad"
      ".local/share/FreeCAD"
      ".local/share/OpenSCAD"
      ".local/share/kicad"
    ];
  };
}
