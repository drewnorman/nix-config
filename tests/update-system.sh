#!/usr/bin/env bash
set -euo pipefail

script=$PWD/scripts/update-system.sh
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
export HOME="$scratch" GIT_CONFIG_NOSYSTEM=1 PATH="$scratch:$PATH" TMPDIR="$scratch"
git init -q
touch flake.nix
echo '{"root":"root","nodes":{"root":{"inputs":{"nixpkgs":"nixpkgs_3","ags":"ags","codex-desktop-linux":"codex-desktop-linux"}}}}' >flake.lock
git add flake.lock
git -c user.name=Test -c user.email=test@example.org commit -qm fixture
cp flake.lock original

# Only the executable in this disposable repo can receive the update.
printf '#!%s\n' "$BASH" >nix
cat >>nix <<'MOCK'
set -eu
echo "$*" >>calls
case "$*" in
  "flake update "*)
    echo updated >flake.lock
    if [[ ${FAIL:-} == signal ]]; then kill -TERM "$PPID"; fi ;;
  "eval "*"builtins.attrNames") echo '["formatting","lint"]' ;;
  "eval "*) echo '{"kernel":"test"}' ;;
  "flake check "*|"build "*|"run "*) ;;
  *) exit 2 ;;
esac
if [[ $* == "${FAIL:-}"* && -n ${FAIL:-} ]]; then exit 12; fi
MOCK
chmod +x nix

refuse() {
  : >calls
  cp flake.lock before
  if bash "$script" "$@" 2>error; then exit 1; fi
  test ! -s calls
  cmp before flake.lock
}
refuse --commit-lock-file
refuse unknown
(
  exec 8<flake.nix
  flock -n 8
  refuse
  grep -Fq 'Another update' error
)
echo >>flake.lock # Keep the lockfile valid so only the Git guard can reject it.
refuse
git add flake.lock
refuse
git show :flake.lock | cmp - flake.lock
cp original flake.lock
refuse # Worktree matches HEAD, index still differs.
git add flake.lock

for stage in 'flake update' eval 'flake check' 'build --no-update-lock-file --no-link' 'build --no-update-lock-file --out-link' run signal; do
  status=0
  FAIL=$stage bash "$script" >output 2>error || status=$?
  if [[ $stage == signal ]]; then test "$status" = 143; else test "$status" = 12; fi
  cmp original flake.lock
done

: >calls
bash "$script" >output
grep -qx 'flake update nixpkgs' calls
grep -Fq '.#checks.x86_64-linux.formatting .#checks.x86_64-linux.lint' calls
grep -Fq '.config.system.build.toplevel' calls
grep -Fq '.pkgs.nvd -- diff /run/current-system ' calls
grep -qx updated flake.lock
git diff --cached --quiet
cp original flake.lock
bash "$script" ags codex-desktop-linux >output
grep -qx 'flake update ags codex-desktop-linux' calls
