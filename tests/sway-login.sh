#!/usr/bin/env bash
set -euo pipefail
login=$PWD/home/drew/config/fish/session.fish
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cd "$dir"
export PATH="$dir:$PATH" HOME="$dir" XDG_RUNTIME_DIR="$dir"
unset DISPLAY WAYLAND_DISPLAY TMUX
python3 -c 'import socket; socket.socket(socket.AF_UNIX).bind("bus")'
printf '#!%s\n' "$BASH" >mock
cat >>mock <<'MOCK'
set -eu
case "${0##*/}" in
  tty) echo "${TTY:-/dev/tty1}" ;;
  systemctl)
    if [[ $1 == list-jobs ]]; then
      echo "${JOB:-}"
    elif [[ -v SLOW && ! -f waited ]]; then
      exit 1
    fi ;;
  dbus-update-activation-environment)
    [[ ! -v BUS_ERROR ]] || exit 1
    echo "$*" >activation ;;
  sleep) touch waited ;;
  *) echo "${0##*/} $*" ;;
esac
MOCK
chmod +x mock
for cmd in tty systemctl systemd-cat dbus-update-activation-environment tmux sleep; do ln -s mock "$cmd"; done

start() { fish --no-config --login "$login"; }
test "$(start)" = 'systemd-cat -t sway sway'
test ! -e waited
test "$(<activation)" = '--systemd DREW_THEME DREW_THEME_NAME DREW_THEME_VARIANT GTK_THEME'
test "$(BUS_ERROR=1 start 2>warning)" = 'systemd-cat -t sway sway'
grep -q 'activation environment' warning
test "$(SLOW=1 start)" = 'systemd-cat -t sway sway'
test -e waited
rm activation
for target in shutdown poweroff reboot halt kexec; do
  test -z "$(JOB="17 $target.target start waiting" start)"
done
test "$(TTY=/dev/tty2 start)" = 'tmux new-session -A -s default'
test "$(WAYLAND_DISPLAY=wayland-1 start)" = 'tmux new-session -A -s default'
test -z "$(DISPLAY=:0 TMUX=inside start)"
test "$(fish --no-config "$login")" = 'tmux new-session -A -s default'
test ! -e activation
