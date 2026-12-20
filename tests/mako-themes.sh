#!/usr/bin/env bash
set -euo pipefail
export HOME="$TMPDIR/home" XDG_RUNTIME_DIR="$TMPDIR/runtime"
mkdir -m 700 "$HOME" "$XDG_RUNTIME_DIR"
export WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
unset DISPLAY SWAYSOCK WAYLAND_DISPLAY XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME
sway -c /dev/null &
compositor=$!
trap 'kill "$compositor" 2>/dev/null || true' EXIT

for _ in {1..100}; do
  for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
    if [[ -S $socket ]]; then
      export WAYLAND_DISPLAY="${socket##*/}"
      break 2
    fi
  done
  sleep 0.05
done
: "${WAYLAND_DISPLAY:?headless Sway did not start}"

for theme in "$@"; do
  mako -c "$theme" &
  daemon=$!
  ready=false
  for _ in {1..100}; do
    kill -0 "$daemon"
    if dbus-send --session --print-reply --dest=org.freedesktop.DBus \
      /org/freedesktop/DBus org.freedesktop.DBus.GetConnectionUnixProcessID \
      string:org.freedesktop.Notifications 2>/dev/null | grep -q "uint32 $daemon$"; then
      ready=true
      break
    fi
    sleep 0.05
  done
  "$ready" || {
    echo "Mako failed to acquire the notification bus" >&2; exit 1
  }
  makoctl reload
  notify-send -t 0 "Theme test"
  makoctl list | grep -F "Theme test"
  kill "$daemon"
  wait "$daemon" || [[ $? == 143 ]]
done
