import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { read, sensorPath } from "../services/hardware"
import { cpuSample, cpuUsage, memoryUsage, temperature } from "../lib/metrics"
import { createPoll } from "ags/time"
import Gtk from "gi://Gtk?version=4.0"

export function PerformanceButton({ popup, setPopup }: PopupProps) {
  return <ToolButton name="performance" className="performance" label="󰓅" popup={popup} setPopup={setPopup} />
}

export function PerformanceContent() {
  const sensor = sensorPath()
  let previous = cpuSample(read("/proc/stat"))
  const percent = (n: number | undefined) => (n === undefined ? "Unavailable" : n + "%")
  const cpu = createPoll("…", 3000, () => {
    const current = cpuSample(read("/proc/stat"))
    const usage = cpuUsage(previous, current)
    previous = current
    return percent(usage)
  })
  const memory = createPoll("…", 5000, () => percent(memoryUsage(read("/proc/meminfo"))))
  const temp = createPoll("…", 5000, () => {
    const value = sensor ? temperature(read(sensor)) : undefined
    return value === undefined ? "Unavailable" : value + "°C"
  })
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="CPU" value={cpu} />
      <Row label="Memory" value={memory} />
      <Row label="Temperature" value={temp} />
    </box>
  )
}
