#!/usr/bin/env bash
set -euo pipefail

if systemctl --user is-active --quiet gammastep.service; then
  systemctl --user stop gammastep.service
  status=disabled
else
  systemctl --user start gammastep.service
  status=enabled
fi
notify-send -t 3000 "Gammastep $status." || true
