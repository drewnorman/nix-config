import type { PopupProps } from "../types"
import { ToolButton } from "../components/Controls"
import { createPoll } from "ags/time"
import GLib from "gi://GLib"
import Gtk from "gi://Gtk?version=4.0"

const clockTime = createPoll("", 1000, () => GLib.DateTime.new_now_local().format("%a %b %d %H:%M")!)
export function Clock({ popup, setPopup }: PopupProps) {
  return <ToolButton name="clock" className="clock" label={clockTime} popup={popup} setPopup={setPopup} />
}

export function ClockContent() {
  return <Gtk.Calendar />
}
