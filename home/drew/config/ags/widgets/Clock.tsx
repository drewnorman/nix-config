import Cairo from "cairo"
import Gdk from "gi://Gdk?version=4.0"
import GLib from "gi://GLib"
import Gtk from "gi://Gtk?version=4.0"
import { onCleanup } from "ags"
import { createPoll } from "ags/time"
import { ToolButton } from "../components/Controls"
import { clockTime } from "../services/hardware"
import type { PopupProps } from "../types"

function clockFace(area: Gtk.DrawingArea) {
  area.set_draw_func((face, cr, width, height) => {
    const time = clockTime()
    const minutes = time.get_minute()
    const hours = (time.get_hour() % 12) + minutes / 60
    const turn = 2 * Math.PI
    cr.translate(width / 2, height / 2)
    Gdk.cairo_set_source_rgba(cr, face.get_color())
    const radius = 7.25
    for (let hour = 0; hour < 12; hour++) {
      const angle = (hour * turn) / 12
      cr.arc(Math.sin(angle) * radius, -Math.cos(angle) * radius, 0.91, 0, turn)
      cr.fill()
    }

    cr.setLineCap(Cairo.LineCap.ROUND)
    function hand(angle: number, length: number, weight: number) {
      cr.setLineWidth(weight)
      cr.moveTo(0, 0)
      cr.lineTo(Math.sin(angle) * length, -Math.cos(angle) * length)
      cr.stroke()
    }
    hand((hours / 12) * turn, 3.4, 1.9)
    hand((minutes / 60) * turn, 5.2, 1.3)
  })
  onCleanup(clockTime.subscribe(() => area.queue_draw()))
}

export function Clock({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="clock"
      className="clock"
      tooltipText={clockTime((time) => time.format("%H:%M · %A, %B %-d")!)}
      popup={popup}
      setPopup={setPopup}
    >
      <Gtk.DrawingArea
        $={clockFace}
        contentWidth={18}
        contentHeight={18}
        halign={Gtk.Align.CENTER}
        valign={Gtk.Align.CENTER}
      />
    </ToolButton>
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
