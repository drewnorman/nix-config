#!/usr/bin/env bash
set -euo pipefail

scripts=$PWD/home/drew/scripts
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
export REAL_SLEEP
REAL_SLEEP=$(command -v sleep)
export PATH="$scratch:$PATH" AIRPODS_ADDRESS=AB:CD XDG_RUNTIME_DIR="$scratch" SWAYSOCK="$scratch/sway-ipc.test.sock"
printf '#!%s\n' "$BASH" >mock
cat >>mock <<'MOCK'
set -eu
echo "$@" >> "${0##*/}.log"
case "${0##*/}" in
  notify-send) exit 1 ;;
  systemctl) exit "${MANAGER_FAIL:-0}" ;;
  swaylock)
    if flock -n "$XDG_RUNTIME_DIR/drew-clipboard.lock" true; then exit 1; fi ;;
  bluetoothctl)
    if [[ $1 == connect && -v SLOW_CONNECT ]]; then
      echo "$$" >pending-connect
      exec "$REAL_SLEEP" 15
    fi
    if [[ $1 == connect ]]; then exit "${CONNECT_FAIL:-0}"; fi
    exit "${FAIL:-0}" ;;
  swaymsg) exit "${FAIL:-0}" ;;
  pactl)
    case "$1" in
      list)
        echo '1 bluez_output.AB_CD_EF.1'
        if [[ -v SLOW_CONNECT && ! -s pending-connect ]]; then exit 0; fi
        if [[ $(grep -c '^list ' pactl.log) -ge ${READY_AFTER:-3} ]]; then
          echo '2 bluez_output.AB_CD.1'
        fi ;;
      set-default-sink) echo "$2" >default-sink ;;
      get-default-sink)
        if [[ -v STUCK ]]; then echo speaker; else cat default-sink; fi ;;
    esac ;;
  gammastep) printf 'Notice: Period: Night\nNotice: Color temperature: 4400K\nNotice: Brightness: 0.80\n' ;;
esac
MOCK
chmod +x mock
for cmd in bluetoothctl notify-send sleep pactl swaymsg swaylock gammastep systemctl; do ln -s mock "$cmd"; done

ACTION=connect bash "$scripts/airpods.sh"
grep -qx 'connect AB:CD' bluetoothctl.log
grep -qx 'set-default-sink bluez_output.AB_CD.1' pactl.log
ACTION=disconnect bash "$scripts/airpods.sh"
if FAIL=1 ACTION=disconnect bash "$scripts/airpods.sh"; then exit 1; fi

# An automatic Bluetooth connection may have already exposed the audio sink.
: >bluetoothctl.log
: >pactl.log
READY_AFTER=1 ACTION=connect bash "$scripts/airpods.sh"
test ! -s bluetoothctl.log
grep -qx 'set-default-sink bluez_output.AB_CD.1' pactl.log

# BlueZ can fail the LE connection while the classic audio profile comes up.
: >pactl.log
CONNECT_FAIL=1 ACTION=connect bash "$scripts/airpods.sh"
grep -qx 'connect AB:CD' bluetoothctl.log
grep -qx 'set-default-sink bluez_output.AB_CD.1' pactl.log

# The audio sink can be ready while bluetoothctl is still negotiating LE.
: >pactl.log
SLOW_CONNECT=1 ACTION=connect timeout 5 bash "$scripts/airpods.sh"
grep -qx 'set-default-sink bluez_output.AB_CD.1' pactl.log
tail -1 notify-send.log | grep -Fq 'AirPods Pro 3 connected.'
if kill -0 "$(cat pending-connect)" 2>/dev/null; then exit 1; fi

for result in 0 1; do
  : >pactl.log
  : >sleep.log
  if READY_AFTER=100 CONNECT_FAIL=$result ACTION=connect bash "$scripts/airpods.sh"; then exit 1; fi
  test "$(wc -l <sleep.log)" -ge 20
  if grep -q '^set-default-sink ' pactl.log; then exit 1; fi
done

# A successful set request alone does not prove the default actually changed.
: >pactl.log
if READY_AFTER=1 STUCK=1 ACTION=connect bash "$scripts/airpods.sh"; then exit 1; fi
grep -qx 'get-default-sink' pactl.log
tail -1 notify-send.log | grep -q 'audio output could not be selected'

if FAIL=1 bash "$scripts/toggle-caps-escape.sh"; then exit 1; fi
bash "$scripts/toggle-caps-escape.sh"
test -f "caps-escape-${SWAYSOCK##*/}"
bash "$scripts/toggle-caps-escape.sh"
test ! -f "caps-escape-${SWAYSOCK##*/}"

export LOCK_RING=0 LOCK_KEY=0 LOCK_INSIDE=0 LOCK_TEXT=0 LOCK_VER=0 LOCK_WRONG=0
bash "$scripts/lock-screen.sh"
test ! -e systemctl.log
mkdir drew-clipboard
bash "$scripts/lock-screen.sh"
bash "$scripts/lock-screen.sh" --idle
head -1 swaylock.log | grep -q -- '--grace 0 '
tail -1 swaylock.log | grep -q -- '--grace 2 '
test "$(grep -c '^--user stop drew-clipboard.service$' systemctl.log)" -eq 2
touch drew-clipboard/history.sqlite
MANAGER_FAIL=1 bash "$scripts/lock-screen.sh"
test ! -e drew-clipboard/history.sqlite
test "$(wc -l <swaylock.log)" -eq 4
flock -n drew-clipboard.lock true
bash "$scripts/gammastep-status.sh" | jq -e '.running and .temperature=="4400K" and .period=="Night" and .brightness=="0.80"'
bash "$scripts/gammastep-toggle.sh"
grep -q 'stop gammastep.service' systemctl.log
if flock "$scratch/drew-presentation.lock" bash "$scripts/gammastep-toggle.sh"; then exit 1; fi
test "$(grep -c 'stop gammastep.service' systemctl.log)" -eq 1

# Fake session sockets and record commands without talking to the desktop.
export HOME="$scratch" XDG_STATE_HOME="$scratch/state"
export GTK_HASH=gtk SWAY_HASH=sway TMUX_HASH=tmux MAKO_HASH=mako AGS_HASH=ags
export DREW_THEME_VARIANT=light GTK_THEME=Adwaita
refresh="$scripts/refresh-theme.sh"
bash "$refresh"
test ! -f "$XDG_STATE_HOME/drew-theme-session"
python3 - <<'PY'
import os, socket
for name in ("bus", os.environ["SWAYSOCK"]):
    with socket.socket(socket.AF_UNIX) as sock:
        sock.bind(name)
PY
for cmd in dbus-update-activation-environment tmux makoctl; do ln -s mock "$cmd"; done
bash "$refresh"
test "$(cat "$XDG_STATE_HOME/drew-theme")" = light
grep -qx 'reload' makoctl.log
grep -qx -- '--user try-restart ags.service' systemctl.log
grep -qx -- '-q reload' swaymsg.log
before=$(sha256sum ./*.log)
bash "$refresh"
test "$before" = "$(sha256sum ./*.log)"
MAKO_HASH=changed bash "$refresh"
test "$(wc -l <makoctl.log)" -eq 2
test "$(grep -c try-restart systemctl.log)" -eq 1
if FAIL=1 SWAY_HASH=changed DREW_THEME_VARIANT=dark bash "$refresh" 2>/dev/null; then exit 1; fi
test ! -f "$XDG_STATE_HOME/drew-theme-session"
test "$(cat "$XDG_STATE_HOME/drew-theme")" = light
SWAY_HASH=changed DREW_THEME_VARIANT=dark bash "$refresh"
test "$(cat "$XDG_STATE_HOME/drew-theme")" = dark
! grep -E 'portal|firefox|chromium' systemctl.log
