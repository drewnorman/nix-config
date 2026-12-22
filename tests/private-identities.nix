{ pkgs, drew }:

let
  inherit (drew.home.persistence."/persist") directories;
in
assert pkgs.lib.any (d: d.directory == ".config/workstation" && d.mode == "0700") directories;
pkgs.runCommand "private-identities"
  {
    nativeBuildInputs = with pkgs; [
      gitMinimal
      openssh
      python3
    ];
  }
  ''
    export HOME="$TMPDIR" GIT_CONFIG_NOSYSTEM=1
    umask 077
    mkdir -p .config/git .ssh
    cp ${drew.xdg.configFile."git/config".source} .config/git/config
    printf '[test]\n  retained = true\n' > .gitconfig.local
    git init -q code/personal/demo
    git init -q code/work/client/demo
    git init -q unrelated
    test "$(git config --get test.retained)" = true
    if git -C code/personal/demo var GIT_AUTHOR_IDENT 2>/dev/null; then exit 1; fi

    python3 -I - ${../scripts/prepare-development.py} <<'PY'
    from pathlib import Path
    import runpy, sys
    helper = runpy.run_path(sys.argv[1])
    git = """
    name = "Personal";
    email = "old@example.invalid";
    condition = "gitdir:~/code/work/";
    name = "Work";
    email = "work@example.invalid";
    """
    ssh = 'header = "Host * !*.internal.example !special";'
    target = Path(".config/workstation")
    files = helper["settings"](git, ssh, "123+test@users.noreply.github.com")
    assert "old@example.invalid" not in str(files)
    assert files["project-roots"] == "personal\nwork\n"
    helper["prepare"](target, files)
    assert all(p.stat().st_mode & 0o777 == 0o600 for p in target.iterdir())
    try:
        helper["prepare"](target, {"gitconfig": "overwritten"})
    except FileExistsError:
        pass
    else:
        raise AssertionError("Existing configuration accepted")
    PY
    test "$(git -C code/personal/demo config user.email)" = '123+test@users.noreply.github.com'
    test "$(git -C code/work/client/demo config user.email)" = 'work@example.invalid'
    if git -C unrelated var GIT_AUTHOR_IDENT 2>/dev/null; then exit 1; fi
    mv .config/workstation/work.gitconfig disabled
    if git -C code/work/client/demo var GIT_AUTHOR_IDENT 2>/dev/null; then exit 1; fi

    # OpenSSH expands ~ via passwd, so map only the test include paths.
    sed "s|~/|$HOME/|g" ${drew.home.file.".ssh/config".source} > .ssh/config
    printf 'Host special *.internal.example\n  IdentityFile /fixture/special\n' > .ssh/config.local
    identity() {
      ssh -G -F .ssh/config "$1" | awk '$1 == "identityfile" {print $2}'
    }
    test "$(identity github.com)" = "$HOME/.ssh/git@github.com"
    test "$(identity ssh.bitbucket.org)" = "$HOME/.ssh/git@bitbucket.org"
    test "$(identity special)" = /fixture/special
    test "$(identity host.internal.example)" = /fixture/special
    test "$(identity other.example)" = '~/.ssh/%r@%h'
    touch "$out"
  ''
