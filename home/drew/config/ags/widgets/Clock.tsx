import GLib from "gi://GLib"
import Gtk from "gi://Gtk?version=4.0"
import { ToolButton } from "../components/Controls"
import { clockTime } from "../services/hardware"
import type { PopupProps } from "../types"

export function Clock({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="clock"
      className="clock"
      label={clockTime}
      tooltipText={clockTime(() => GLib.DateTime.new_now_local().format("Calendar · %A, %B %-d")!)}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function ClockContent() {
  return <Gtk.Calendar />
}
