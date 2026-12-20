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
  sleep) touch waited ;;
  *) echo "${0##*/} $*" ;;
esac
MOCK
chmod +x mock
for cmd in tty systemctl systemd-cat tmux sleep; do ln -s mock "$cmd"; done

start() { fish --no-config --login "$login"; }
test "$(start)" = 'systemd-cat -t sway sway'
test ! -e waited
test "$(SLOW=1 start)" = 'systemd-cat -t sway sway'
test -e waited
for target in shutdown poweroff reboot halt kexec; do
  test -z "$(JOB="17 $target.target start waiting" start)"
done
test "$(TTY=/dev/tty2 start)" = 'tmux new-session -A -s default'
test "$(WAYLAND_DISPLAY=wayland-1 start)" = 'tmux new-session -A -s default'
test -z "$(DISPLAY=:0 TMUX=inside start)"
test "$(fish --no-config "$login")" = 'tmux new-session -A -s default'
