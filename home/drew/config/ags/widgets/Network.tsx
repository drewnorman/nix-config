import type { wifiStatus } from "../lib/network"
import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { link, watchWifi } from "../services/network"
import { For } from "ags"
import Gtk from "gi://Gtk?version=4.0"

export function NetworkButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="network"
      className="network"
      label={link((l) => l.icon)}
      tooltipText={link((l) => `Network · ${l.medium}`)}
      popup={popup}
      setPopup={setPopup}
    />
  )
}
export function NetworkContent() {
  const { wifi, scan } = watchWifi()
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Status" value={link((l) => l.status)} />
      <Row label="SSID" value={wifi((w) => w.ssid)} />
      <Row label="Signal" value={wifi((w) => w.signal)} />
      <button sensitive={wifi((w) => !!w.path && !w.scanning)} onClicked={scan}>
        <label label={wifi((w) => (w.scanning ? "Scanning…" : "Scan Wi-Fi"))} />
      </button>
      <For each={wifi((w) => w.networks)}>
        {(network: ReturnType<typeof wifiStatus>["networks"][number]) => (
          <box class={network.connected ? "network-row active" : "network-row"} spacing={8}>
            <label class="network-lock" label={network.locked ? "" : ""} />
            <label hexpand xalign={0} ellipsize={3} label={network.ssid} />
          </box>
        )}
      </For>
    </box>
  )
}
