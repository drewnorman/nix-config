{ pkgs }:

{
  # Only this repository's own shell installs its Git hooks.
  default = import ./shell.nix { inherit pkgs; };

  wordpress = pkgs.mkShell {
    packages = with pkgs; [
      php
      phpPackages.composer
      phpPackages.php-cs-fixer
      wp-cli
    ];
  };

  frontend = pkgs.mkShell {
    packages = with pkgs; [
      nodejs
      yarn
      typescript
      prettier
      playwright-test
    ];
  };

  haskell = pkgs.mkShell {
    packages = with pkgs; [
      haskellPackages.ghc
      cabal-install
      haskell-language-server
      hlint
      fourmolu
    ];
  };

  electronics = pkgs.mkShell {
    packages = with pkgs; [
      ngspice
      iverilog
    ];
  };

  # mkShell supplies the stdenv C/C++ compiler and Make.
  native = pkgs.mkShell {
    packages = with pkgs; [
      cmake
      ninja
      pkg-config
      gdb
    ];
  };
}
