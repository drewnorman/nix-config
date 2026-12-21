#!/usr/bin/env bash
# Only run inside the Nix check with a private compositor and socket directory.
set -euo pipefail
[[ $HOME == "$TMPDIR" && $XDG_RUNTIME_DIR == "$TMPDIR" && $TMUX_TMPDIR == "$TMPDIR" && -f sway.conf ]]
unset SWAYSOCK WAYLAND_DISPLAY DISPLAY TMUX
WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 sway -c "$PWD/sway.conf" >sway.log 2>&1 &
pid=$!
export SWAYSOCK="$TMPDIR/sway-ipc.$UID.$pid.sock"
cleanup() {
  if [[ $? != 0 ]]; then
    tail -50 sway.log
    ps -o pid,ppid,comm -e
    tmux list-sessions || true
    swaymsg -rt get_tree | jq '.. | objects | select(.app_id?) | {id,app_id,focused}' || true
  fi
  tmux kill-server 2>/dev/null || true
  kill "$pid" 2>/dev/null || true
  wait "$pid" || true
}
trap cleanup EXIT
until_true() {
  for _ in {1..100}; do
    if "$@" 2>/dev/null; then return; fi
    sleep .05
  done
  echo "Timed out waiting for $*" >&2
  return 1
}
until_true test -S "$SWAYSOCK"
export WAYLAND_DISPLAY=wayland-1
until_true test -S "$TMPDIR/$WAYLAND_DISPLAY"
windows() { swaymsg -rt get_tree | jq -e "[.. | objects | select(.app_id?)] | $1" >/dev/null; }
picker() {
  wtype -M alt -k p -m alt
  until_true windows 'any(.app_id == "drew-project-picker" and .focused and .type == "floating_con")'
  until_true pgrep -x fzf >/dev/null
  sleep .3
}
attached() {
  [[ $(tmux list-clients -F '#{session_name}' | grep -c "^project-$1-") == 1 ]]
}
for key in a r c; do
  wtype -M alt -M shift -P p -k "$key" -p p -m shift -m alt
  until_true test -e "chord-$key"
done
wtype -k Print
until_true test -e chord-copy
wtype -M shift -k Print -m shift
until_true test -e chord-annotate
wtype -M alt -k Print -m alt
until_true test -e chord-output
windows 'length == 0'
picker
wtype -s 300 -k Escape -s 150
until_true windows 'length == 0'
if tmux list-sessions 2>/dev/null; then exit 1; fi
picker
wtype -s 200 alpha -s 50 -k Return -s 100
until_true attached alpha
until_true windows 'length == 1 and .[0].app_id == "Alacritty"'
alpha=$(swaymsg -rt get_tree | jq '.. | objects | select(.app_id?) | .id')
picker
wtype -s 200 beta -s 50 -k Return -s 100
until_true attached beta
until_true windows 'length == 2'
picker
wtype -s 200 alpha -s 50 -k Return -s 100
until_true windows "length == 2 and any(.id == $alpha and .focused)"
# Reopening the focused project with Ctrl-S adds a shell, not a terminal.
picker
wtype -s 200 -M ctrl -k s -m ctrl -s 100
until_true windows 'length == 2'
test "$(tmux list-sessions -F '#{session_name} #{session_windows}' | awk '/project-alpha-/ {print $2}')" == 2
# A switched client must not be mistaken for its original session.
tmux new-session -d -s default
tmux switch-client -c "$(tmux list-clients -F '#{client_name} #{session_name}' | awk '/project-alpha-/ {print $1}')" -t default
picker
wtype -s 200 alpha -s 50 -k Return -s 100
until_true attached alpha
until_true windows 'length == 3'
test "$(tmux list-clients -F '#{session_name}' | grep -cx default)" == 1
