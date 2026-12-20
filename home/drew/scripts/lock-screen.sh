#!/usr/bin/env bash
set -euo pipefail

# Only the idle timeout allows accidental input to dismiss the lock.
grace=0
if [ "${1:-}" = "--idle" ]; then
  grace=2
fi

exec swaylock \
  --daemonize \
  --screenshots \
  --clock \
  --indicator \
  --indicator-radius 100 \
  --indicator-thickness 7 \
  --effect-blur 7x5 \
  --effect-vignette 0.5:0.5 \
  --ring-color "$LOCK_RING" \
  --key-hl-color "$LOCK_KEY" \
  --line-color 00000000 \
  --inside-color "$LOCK_INSIDE" \
  --separator-color 00000000 \
  --text-color "$LOCK_TEXT" \
  --text-clear-color "$LOCK_TEXT" \
  --text-caps-lock-color "$LOCK_TEXT" \
  --text-ver-color "$LOCK_VER" \
  --text-wrong-color "$LOCK_WRONG" \
  --layout-text-color "$LOCK_TEXT" \
  --grace "$grace" \
  --fade-in 0.2
