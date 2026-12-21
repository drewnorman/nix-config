{
  pkgs ? import <nixpkgs> { },
  ...
}:

pkgs.mkShell {
  packages = with pkgs; [
    git
    home-manager
    nix
    nixfmt
    treefmt
    deadnix
    statix
    stylua
    prettier
    shfmt
    shellcheck
    python3
    typescript
    just
  ];

  shellHook = ''
    git config core.hooksPath .githooks
  '';
}
