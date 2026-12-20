import type { PopupProps } from "../types"
import { ToolButton } from "../components/Controls"
import { clockTime } from "../services/hardware"
import Gtk from "gi://Gtk?version=4.0"

export function Clock({ popup, setPopup }: PopupProps) {
  return <ToolButton name="clock" className="clock" label={clockTime} popup={popup} setPopup={setPopup} />
}

export function ClockContent() {
  return <Gtk.Calendar />
}
