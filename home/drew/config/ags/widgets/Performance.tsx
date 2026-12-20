import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { sh } from "../lib/commands"
import { createPoll } from "ags/time"
import Gtk from "gi://Gtk?version=4.0"

export function PerformanceButton({ popup, setPopup }: PopupProps) {
  return <ToolButton name="performance" className="performance" label="󰓅" popup={popup} setPopup={setPopup} />
}

export function PerformanceContent() {
  const cpu = createPoll("0%", 3000, sh("top -bn1 | awk '/Cpu\\(s\\)/ { printf \"%d%%\", 100 - $8 }'"))
  const memory = createPoll("0%", 5000, sh("free | awk '/Mem:/ { printf \"%d%%\", $3 * 100 / $2 }'"))
  const temp = createPoll(
    "",
    5000,
    sh(
      'for t in /sys/class/thermal/thermal_zone*/temp; do awk \'{ printf "%d°C", $1 / 1000 }\' "$t"; break; done',
    ),
  )

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="CPU" value={cpu} />
      <Row label="Memory" value={memory} />
      <Row label="Temperature" value={temp} />
    </box>
  )
}
