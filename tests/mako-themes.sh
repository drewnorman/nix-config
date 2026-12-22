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

# Only the private headless output is available here. Compare frames without saving them.
frame() { grim -t ppm - | cksum; }
empty=$(frame)
expect_frame() {
  for _ in {1..30}; do
    if [[ $1 == empty && $(frame) == "$empty" ]] || [[ $1 == visible && $(frame) != "$empty" ]]; then return 0; fi
    sleep .05
  done
  echo "Expected $1 notification frame" >&2
  return 1
}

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
  # Leave an overflowing stack visible so both modes must hide the count too.
  python3 -I "$LAYOUT_TEST"
  makoctl mode -a do-not-disturb
  expect_frame empty
  notify-send -u critical -t 0 "During DND"
  makoctl reload
  makoctl mode | grep -Fx do-not-disturb
  makoctl list | grep -F "During DND"
  expect_frame empty
  # Either owner can leave while the other continues to suppress notifications.
  makoctl mode -a drew-presentation
  makoctl mode -r do-not-disturb
  expect_frame empty
  makoctl mode -r drew-presentation
  expect_frame visible
  makoctl mode -a drew-presentation
  expect_frame empty
  makoctl mode -a do-not-disturb
  makoctl mode -r drew-presentation
  expect_frame empty
  makoctl mode -r do-not-disturb
  expect_frame visible
  makoctl dismiss --all
  expect_frame empty
  kill "$daemon"
  wait "$daemon" || [[ $? == 143 ]]
done

DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" NOTIFY_SOCKET="$XDG_RUNTIME_DIR/ready" \
  python3 -I "$PRESENTATION_TEST" "$PRESENTATION_SOURCE" "$1"
