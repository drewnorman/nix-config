import { createComputed, createState, onCleanup } from "ags"
import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { powerDetails } from "../lib/power"
import { power, read } from "../services/hardware"
import Gtk from "gi://Gtk?version=4.0"

export function PowerButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="power"
      className="power"
      label={power((p) => p.icon)}
      tooltipText={power(
        (p) =>
          `Power · ${p.source} · ${p.capacity === "Unavailable" ? "Battery unavailable" : p.capacity + " · " + p.status}`,
      )}
      popup={popup}
      setPopup={setPopup}
    />
  )
}
export function PowerContent() {
  // Refresh on GUdev changes and while the charge level stays steady between events.
  const [tick, setTick] = createState(0)
  const timer = setInterval(() => setTick(tick() + 1), 5000)
  onCleanup(() => clearInterval(timer))
  const details = createComputed(() => {
    tick()
    return powerDetails(power().status, read)
  })
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Battery" value={power((p) => p.capacity)} />
      <Row label="Power source" value={power((p) => p.source)} />
      <Row label="Status" value={power((p) => p.status)} />
      <Row label="Estimated runtime" value={details((p) => p.runtime)} />
      <Row label="Charge / discharge rate" value={details((p) => p.rate)} />
      <Row label="Battery health" value={details((p) => p.health)} />
      <Row label="Cycle count" value={details((p) => p.cycles)} />
      <Row label="Start charging" value={details((p) => p.start)} />
      <Row label="Stop charging" value={details((p) => p.stop)} />
      <Row label="TLP profile" value={details((p) => p.tlp)} />
      <Row label="Firmware profile" value={details((p) => p.firmware)} />
    </box>
  )
}
