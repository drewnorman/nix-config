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
  notify-send -t 0 "Theme test"
  expect_frame visible
  # Sample the top padding of the card against the blank headless desktop.
  python3 -I - <<'PY'
import subprocess

frame = subprocess.check_output(["grim", "-t", "ppm", "-"])
magic, width, height, depth, _ = frame.split(maxsplit=4)
assert magic == b"P6" and depth == b"255"
width, height = int(width), int(height)
start = len(frame) - (height - 20) * width * 3
row = frame[start : start + width * 3]
card = [x for x in range(width) if row[x * 3 : x * 3 + 3] != row[:3]]
assert card and abs(card[0] + card[-1] - (width - 1)) <= 1, "Expected a top-centered notification"
PY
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
