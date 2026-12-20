export function cpuSample(raw: string) {
  const [name, ...fields] = raw.split("\n", 1)[0].trim().split(/\s+/)
  // guest and guest_nice are already included in user and nice.
  const ticks = fields.slice(0, 8).map(Number)
  if (name !== "cpu" || ticks.length !== 8 || !ticks.every((n) => Number.isSafeInteger(n) && n >= 0)) return
  return { total: ticks.reduce((a, b) => a + b), idle: ticks[3] + ticks[4] }
}
export function cpuUsage(previous: ReturnType<typeof cpuSample>, current: ReturnType<typeof cpuSample>) {
  if (!previous || !current) return
  const total = current.total - previous.total,
    idle = current.idle - previous.idle
  if (total > 0 && idle >= 0 && idle <= total) return Math.round((100 * (total - idle)) / total)
}
export function memoryUsage(raw: string) {
  const total = Number(/^MemTotal:\s+(\d+) kB$/m.exec(raw)?.[1])
  const available = Number(/^MemAvailable:\s+(\d+) kB$/m.exec(raw)?.[1])
  if (total > 0 && available >= 0 && available <= total)
    return Math.round((100 * (total - available)) / total)
}
export function temperature(raw: string) {
  if (!/^-?\d+$/.test(raw)) return
  const value = Number(raw) / 1000
  if (value >= -40 && value <= 150) return Math.round(value)
}
export function cpuSensor(zones: { path: string; type: string }[]) {
  for (const name of ["x86_pkg_temp", "TCPU", "cpu-thermal"]) {
    const zone = zones.find((z) => z.type === name)
    if (zone) return zone.path + "/temp"
  }
}
export function batteryIcon(ac: string, capacity: string) {
  if (ac === "1") return "󰚥"
  if (!/^\d+$/.test(capacity) || Number(capacity) > 100) return "?"
  const n = Number(capacity)
  return n <= 15 ? "󰁺" : n <= 30 ? "󰁼" : n <= 55 ? "󰁾" : n <= 80 ? "󰂀" : "󰁹"
}
