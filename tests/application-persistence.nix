{ pkgs, home }:

let
  store = home.persistence."/persist";
  directories = map (entry: entry.directory) store.directories;
  files = map (entry: entry.file) store.files;
  required = [
    ".config/kicad"
    ".local/share/kicad"
    ".mozilla"
    ".task"
  ];
  missing = builtins.filter (path: !(builtins.elem path directories)) required;
in
assert pkgs.lib.assertMsg (
  missing == [ ]
) "Missing persistent directories: ${builtins.toJSON missing}";
assert pkgs.lib.assertMsg (builtins.elem ".taskrc" files)
  "Missing persistent Taskwarrior configuration";
pkgs.runCommand "application-persistence" { } ''
  export HOME="$TMPDIR/home"
  mkdir -p "$HOME/.task"
  touch "$HOME/.taskrc"
  ${pkgs.taskwarrior3}/bin/task add "Persistence check"
  test -s "$HOME/.task/taskchampion.sqlite3"
  touch "$out"
''
