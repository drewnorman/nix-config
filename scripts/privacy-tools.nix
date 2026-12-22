# Resolve the pinned tools without importing the working tree into the store.
let
  lock = builtins.fromJSON (builtins.readFile ../flake.lock);
  source = builtins.fetchTree lock.nodes.${lock.nodes.root.inputs.nixpkgs}.locked;
  pkgs = import source {
    config = { };
    overlays = [ ];
  };
in
[
  pkgs.gitleaks
  (pkgs.python3.withPackages (p: [ p.pyyaml ]))
]
