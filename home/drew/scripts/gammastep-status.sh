#!/usr/bin/env bash
set -euo pipefail

running=false
if systemctl --user is-active --quiet gammastep.service; then
  running=true
fi
period=Unknown
temperature=Unknown
brightness=Unknown
if status=$(LC_ALL=C gammastep -p -c "${XDG_CONFIG_HOME:-$HOME/.config}/gammastep/config.ini" 2>&1); then
  while IFS= read -r line; do
    case "$line" in
    *"Period: "*) period=${line##*Period: } ;;
    *"Color temperature: "*) temperature=${line##*Color temperature: } ;;
    *"Brightness: "*) brightness=${line##*Brightness: } ;;
    esac
  done <<<"$status"
fi
jq -cn --argjson running "$running" --arg period "$period" \
  --arg temperature "$temperature" --arg brightness "$brightness" \
  '{running: $running, period: $period, temperature: $temperature, brightness: $brightness}'
