{ config, pkgs, ... }:

{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = [ "~/.ssh/config.local" ];
    settings = {
      "github.com" = config.lib.dag.entryBefore [ "wildcardIdentity" ] {
        User = "git";
        IdentityFile = "~/.ssh/git@github.com";
        IdentitiesOnly = true;
      };

      "ssh.bitbucket.org" = config.lib.dag.entryBefore [ "wildcardIdentity" ] {
        User = "git";
        IdentityFile = "~/.ssh/git@bitbucket.org";
        IdentitiesOnly = true;
      };

      wildcardIdentity =
        config.lib.dag.entryAfter
          [
            "github.com"
            "ssh.bitbucket.org"
          ]
          {
            header = "Host *";
            IdentityFile = "~/.ssh/%r@%h";
          };
    };
  };
  home.file.".ssh/config".force = true;

  home.activation.writeMutableSshConfig = config.lib.dag.entryAfter [ "linkGeneration" ] ''
    ssh_dir="${config.home.homeDirectory}/.ssh"
    ssh_config="$ssh_dir/config"

    run ${pkgs.coreutils}/bin/install -d -m 700 "$ssh_dir"
    if [ -e "$ssh_config" ]; then
      if [[ -v DRY_RUN ]]; then
        echo "${pkgs.coreutils}/bin/install -m 600 -T $ssh_config <temporary file>"
        echo "${pkgs.coreutils}/bin/mv <temporary file> $ssh_config"
      else
        config_tmp="$(${pkgs.coreutils}/bin/mktemp "$ssh_dir/config.XXXXXX")"
        ${pkgs.coreutils}/bin/install -m 600 -T "$ssh_config" "$config_tmp"
        ${pkgs.coreutils}/bin/mv -f "$config_tmp" "$ssh_config"
      fi
    fi
    run ${pkgs.coreutils}/bin/chmod 700 "$ssh_dir"
    if [ -e "$ssh_config" ]; then
      run ${pkgs.coreutils}/bin/chmod 600 "$ssh_config"
    fi
  '';

  home.persistence."/persist" = {
    directories = [
      ".ssh"
    ];
  };
}
