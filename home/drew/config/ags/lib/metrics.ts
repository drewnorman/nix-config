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
  const zone = zones.find((z) => z.type === "x86_pkg_temp")
  if (zone) return zone.path + "/temp"
}
export function fanSpeeds(inputs: string[]) {
  const speeds = inputs.filter((raw) => /^\d+$/.test(raw))
  if (speeds.length) return speeds.join(" / ") + " RPM"
}
export function capacity(used: number, total: number) {
  if (!Number.isSafeInteger(used) || !Number.isSafeInteger(total) || total <= 0 || used < 0 || used > total)
    return
  const gib = (n: number) => (n / 2 ** 30).toFixed(1)
  return `${gib(used)} / ${gib(total)} GiB (${Math.round((100 * used) / total)}%)`
}
// /proc/swaps reports logical KiB, independent of ZRAM's compression ratio.
export function zramUsage(swaps: string) {
  let total = 0
  let used = 0
  for (const line of swaps.split("\n")) {
    const [device, , size, inUse] = line.split(/\s+/)
    if (!/^\/dev\/zram\d+$/.test(device)) continue
    if (!/^\d+$/.test(size) || !/^\d+$/.test(inUse) || Number(inUse) > Number(size)) return
    total += Number(size)
    used += Number(inUse)
  }
  return capacity(used * 1024, total * 1024)
}
export function failedServiceCount(reply: unknown) {
  if (!Array.isArray(reply) || !Array.isArray(reply[0])) return
  const rows = reply[0]
  if (!rows.every((row) => Array.isArray(row) && typeof row[0] === "string" && typeof row[3] === "string"))
    return
  return rows.filter((row) => row[0].endsWith(".service") && row[3] === "failed").length
}
export function kernelReboot(targets: string) {
  const paths = targets.split("\n")
  if (paths.length !== 2 || !paths.every((p) => p.startsWith("/"))) return
  return paths[0] === paths[1] ? "Not required" : "Required"
}
export function batteryIcon(ac: string, capacity: string) {
  if (ac === "1") return "󰚥"
  if (!/^\d+$/.test(capacity) || Number(capacity) > 100) return "?"
  const n = Number(capacity)
  return n <= 15 ? "󰁺" : n <= 30 ? "󰁼" : n <= 55 ? "󰁾" : n <= 80 ? "󰂀" : "󰁹"
}
