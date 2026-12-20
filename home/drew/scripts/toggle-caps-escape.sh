#!/usr/bin/env bash
set -euo pipefail

state="${XDG_RUNTIME_DIR:?}/caps-escape-${SWAYSOCK##*/}"
if [[ -f $state ]]; then
  swaymsg 'input type:keyboard xkb_options ""'
  rm -f "$state"
  result=disabled
else
  swaymsg 'input type:keyboard xkb_options caps:swapescape'
  touch "$state"
  result=enabled
fi
notify-send -t 3000 "Caps/Escape swap $result." || true
