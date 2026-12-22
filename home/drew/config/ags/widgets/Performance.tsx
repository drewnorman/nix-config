import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { fanPaths, read, sensorPath } from "../services/hardware"
import { watchHealth } from "../services/performance"
import { cpuSample, cpuUsage, fanSpeeds, memoryUsage, temperature, zramUsage } from "../lib/metrics"
import { createPoll } from "ags/time"
import Gtk from "gi://Gtk?version=4.0"

export function PerformanceButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="performance"
      className="performance"
      label="󰓅"
      tooltipText="Performance · CPU, memory and system health"
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function PerformanceContent() {
  const sensor = sensorPath()
  const fans = fanPaths()
  const health = watchHealth()
  let previous = cpuSample(read("/proc/stat"))
  const percent = (n: number | undefined) => (n === undefined ? "Unavailable" : n + "%")
  const cpu = createPoll("…", 3000, () => {
    const current = cpuSample(read("/proc/stat"))
    const usage = cpuUsage(previous, current)
    previous = current
    return percent(usage)
  })
  const stats = createPoll({ memory: "…", temp: "…", zram: "…", fans: "…" }, 5000, () => {
    const value = sensor ? temperature(read(sensor)) : undefined
    return {
      memory: percent(memoryUsage(read("/proc/meminfo"))),
      temp: value === undefined ? "Unavailable" : value + "°C",
      zram: zramUsage(read("/proc/swaps")) ?? "Unavailable",
      fans: fanSpeeds(fans.map(read)) ?? "Unavailable",
    }
  })
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="CPU" value={cpu} />
      <Row label="CPU package" value={stats((s) => s.temp)} />
      <Row label="Fans" value={stats((s) => s.fans)} />
      <Row label="Memory" value={stats((s) => s.memory)} />
      <Row label="ZRAM swap" value={stats((s) => s.zram)} />
      <Row label="Storage" value={health.storage} />
      <Row label="Failed system services" value={health.system} />
      <Row label="Failed user services" value={health.user} />
      <Row label="Kernel reboot" value={health.kernel} />
    </box>
  )
}
