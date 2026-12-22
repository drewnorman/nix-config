import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { For, createBinding } from "ags"
import AstalBluetooth from "gi://AstalBluetooth"
import Gtk from "gi://Gtk?version=4.0"

const bluetooth = AstalBluetooth.get_default()
const bluetoothConnected = createBinding(bluetooth, "isConnected")
export function BluetoothButton({ popup, setPopup }: PopupProps) {
  const label = bluetoothConnected((connected) => (connected ? "󰂱" : "󰂲"))

  return (
    <ToolButton
      name="bluetooth"
      className="bluetooth"
      label={label}
      tooltipText={bluetoothConnected((on) =>
        on ? "Bluetooth · Connected" : "Bluetooth · No connected devices",
      )}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function BluetoothContent() {
  const devices = createBinding(bluetooth, "devices")

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row
        label="Status"
        value={bluetoothConnected((connected) => (connected ? "Connected" : "Disconnected"))}
      />
      <label class="section-title" xalign={0} label="Connected devices" />
      <label
        class="choice readonly-choice"
        xalign={0}
        visible={bluetoothConnected((connected) => !connected)}
        label="No connected devices"
      />
      <For each={devices}>
        {(device) => (
          <box class="choice active readonly-choice" visible={createBinding(device, "connected")} spacing={8}>
            <label
              xalign={0}
              ellipsize={3}
              maxWidthChars={36}
              label={createBinding(device, "alias")((alias) => alias || "Bluetooth device")}
            />
          </box>
        )}
      </For>
    </box>
  )
}
