#!/usr/bin/env bash
set -euo pipefail

# Serialize the ordinary toggle with presentation startup, shutdown and recovery.
exec 9>"${XDG_RUNTIME_DIR:?}/drew-presentation.lock"
flock -n 9 || exit 1
[[ ! -e $XDG_RUNTIME_DIR/drew-presentation/restore-gammastep ]] || exit 1

if systemctl --user is-active --quiet gammastep.service; then
  systemctl --user stop gammastep.service
  status=disabled
else
  systemctl --user start gammastep.service
  status=enabled
fi
notify-send -t 3000 "Gammastep $status." || true
