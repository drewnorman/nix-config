{ lib, ... }:
{
  projectRootFile = "flake.nix";
  programs = {
    nixfmt.enable = true;
    stylua.enable = true;
    prettier.enable = true;
    shfmt = {
      enable = true;
      indent_size = 2;
    };
  };
  settings = {
    global.excludes = [
      ".direnv/**"
      "result*"
      "secrets/**"
      ".sops.yaml"
      "flake.lock"
      "**/*lock*.json"
      "**/node_modules/**"
      "**/*.jpg"
    ];
    formatter = {
      prettier.includes = lib.mkForce [
        "*.ts"
        "*.tsx"
        "*.css"
        "*.scss"
      ];
      shfmt.includes = lib.mkForce [
        "*.sh"
        ".githooks/commit-msg"
      ];
    };
  };
}
