import type { WifiNetwork, PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { networkIcon } from "../services/status"
import { run, sh } from "../lib/commands"
import { parseArray } from "../lib/status"
import { For, With, createBinding } from "ags"
import { createPoll } from "ags/time"
import AstalNetwork from "gi://AstalNetwork"
import Gtk from "gi://Gtk?version=4.0"

const iwdStationPath =
  "busctl tree net.connman.iwd 2>/dev/null | awk '/\\/net\\/connman\\/iwd\\/[0-9]+\\/[0-9]+$/ { print $NF; exit }'"
export function NetworkButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton name="network" className="network" label={networkIcon} popup={popup} setPopup={setPopup} />
  )
}

export function NetworkContent() {
  const network = AstalNetwork.get_default()
  const wifi = network ? createBinding(network, "wifi") : null
  const status = createPoll(
    "Disconnected",
    10000,
    sh("ip -brief addr show scope global | awk '{print $1\": \"$3}' | paste -sd '\\n' - || true"),
  )
  const networks = createPoll(
    "[]",
    10000,
    sh(
      `station=$(${iwdStationPath}); if [ -z "$station" ]; then printf '[]'; exit 0; fi; busctl --json=short call net.connman.iwd "$station" net.connman.iwd.Station GetOrderedNetworks 2>/dev/null | jq -r '.data[0][][0]' | head -n 8 | while IFS= read -r path; do name=$(busctl --json=short get-property net.connman.iwd "$path" net.connman.iwd.Network Name 2>/dev/null | jq -r '.data // empty'); type=$(busctl --json=short get-property net.connman.iwd "$path" net.connman.iwd.Network Type 2>/dev/null | jq -r '.data // empty'); connected=$(busctl --json=short get-property net.connman.iwd "$path" net.connman.iwd.Network Connected 2>/dev/null | jq -r '.data // false'); [ -n "$name" ] && jq -cn --arg ssid "$name" --arg type "$type" --argjson connected "$connected" '{ssid: $ssid, locked: ($type != "open"), connected: $connected}'; done | jq -s -c '.'`,
    ),
  )

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Status" value={status} />
      <With value={wifi as any}>
        {(w: any) =>
          w && (
            <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
              <Row label="SSID" value={w.ssid || "Unknown"} />
              <Row label="Signal" value={`${w.strength ?? 0}%`} />
            </box>
          )
        }
      </With>
      <button
        onClicked={() =>
          run(
            sh(
              `station=$(${iwdStationPath}); [ -n "$station" ] && busctl call net.connman.iwd "$station" net.connman.iwd.Station Scan`,
            ),
          )
        }
      >
        <label label="Scan Wi-Fi" />
      </button>
      <For each={networks((raw) => parseArray<WifiNetwork>(raw))}>
        {(network: WifiNetwork) => (
          <box class={network.connected ? "network-row active" : "network-row"} spacing={8}>
            <label class="network-lock" label={network.locked ? "" : ""} />
            <label hexpand xalign={0} ellipsize={3} label={network.ssid} />
          </box>
        )}
      </For>
    </box>
  )
}
