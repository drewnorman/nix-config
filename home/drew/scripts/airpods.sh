#!/usr/bin/env bash
set -euo pipefail

notify() {
  notify-send -t 3000 "AirPods Pro 3 $1" || true
}

airpods_sink() {
  local prefix="bluez_output.${AIRPODS_ADDRESS//:/_}"
  timeout 1 pactl list short sinks | awk -v prefix="$prefix" '$2 == prefix || index($2, prefix ".") == 1 {print $2; exit}'
}

connect_pid=
stop_connect_client() {
  if [[ -n $connect_pid ]]; then
    kill "$connect_pid" 2>/dev/null || true
    wait "$connect_pid" 2>/dev/null || true
  fi
}

select_sink() {
  local sink attempts=0
  while ((attempts < 20)); do
    # Keep the full discovery grace period after the Bluetooth client exits.
    if [[ -n $connect_pid ]] && ! kill -0 "$connect_pid" 2>/dev/null; then
      wait "$connect_pid" || failure='failed to connect.'
      connect_pid=
    fi
    sink=$(airpods_sink) || return 1
    if [[ -n $sink ]] && timeout 1 pactl set-default-sink "$sink" &&
      [[ $(timeout 1 pactl get-default-sink) == "$sink" ]]; then
      return 0
    fi
    if [[ -z $connect_pid || -n $sink ]]; then ((attempts += 1)); fi
    sleep 0.25
  done
  return 1
}

case "$ACTION" in
connect)
  notify 'connecting…'
  failure='connected, but the audio output could not be selected.'
  # A2DP can be ready long before BlueZ finishes negotiating LE.
  if [[ -z $(airpods_sink) ]]; then
    if bluetoothctl power on; then
      trap stop_connect_client EXIT
      timeout -k 2 50 bluetoothctl connect "$AIRPODS_ADDRESS" &
      connect_pid=$!
    else
      failure='failed to connect.'
    fi
  fi
  if ! select_sink; then
    notify "$failure"
    exit 1
  fi
  notify 'connected.'
  ;;
disconnect)
  if ! bluetoothctl disconnect "$AIRPODS_ADDRESS"; then
    notify 'failed to disconnect.'
    exit 1
  fi
  notify 'disconnected.'
  ;;
*) exit 2 ;;
esac
