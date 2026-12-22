import GLib from "gi://GLib"
import Gtk from "gi://Gtk?version=4.0"
import { createPoll } from "ags/time"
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
  // This scope exists only while the popup is open. The bar ticks once a minute.
  const local = () => GLib.DateTime.new_now_local()
  const now = createPoll(local(), 1000, local)
  const format = (pattern: string) => now((time) => time.format(pattern)!)
  return (
    <box class="clock-panel" orientation={Gtk.Orientation.VERTICAL} spacing={10}>
      <box class="clock-summary" orientation={Gtk.Orientation.VERTICAL} spacing={4}>
        <box spacing={16}>
          <label class="clock-time" hexpand xalign={0} label={format("%H:%M:%S")} />
          <label class="clock-zone" label={format("%Z · UTC%:z")} />
        </box>
        <box spacing={16}>
          <label hexpand xalign={0} label={format("%A, %B %-d, %Y")} />
          <label class="clock-week" label={format("Week %V")} />
        </box>
      </box>
      <Gtk.Calendar />
    </box>
  )
}
