import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { power } from "../services/hardware"
import Gtk from "gi://Gtk?version=4.0"

export function PowerButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="power"
      className="power"
      label={power((p) => p.icon)}
      popup={popup}
      setPopup={setPopup}
    />
  )
}
export function PowerContent() {
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Battery" value={power((p) => p.details)} />
      <Row label="AC" value={power((p) => p.ac)} />
    </box>
  )
}
