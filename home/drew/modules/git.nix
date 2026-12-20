{
  home.file.".gitignore".text = ''
    .rgignore
    /.config/nvim/.nvimlog
    /.cache
    /.local/share/containers
    /.local/share/docker
    /bin
    /docker
    /downloads
    /pictures
    /target
    /notes
    /.zshrc.local

    # AI tooling
    **/.mcp.json
    **/.claude/
    **/AGENTS.md
    **/.claude/settings.local.json
    /.codex
  '';

  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      core = {
        editor = "nvim";
        excludesFile = "~/.gitignore";
      };
      credential.helper = "cache";
      include.path = "~/.gitconfig.local";
      init.defaultBranch = "master";
      merge.tool = "vimdiff";
      mergetool."vimdiff".path = "nvim";
      pull.rebase = true;
      user = {
        name = "Example User";
        email = "personal@example.org";
        useConfigOnly = true;
      };
    };
    includes = [
      {
        condition = "gitdir:**/code/work/";
        contents.user = {
          name = "Example User";
          email = "work@example.org";
        };
      }
    ];
  };

  programs.gh = {
    enable = true;
    settings.git_protocol = "ssh";
  };

  programs.lazygit.enable = true;

  home.persistence."/persist" = {
    directories = [
      ".config/gh"
      ".config/lazygit"
    ];
    files = [
      ".gitconfig.local"
    ];
  };
}
