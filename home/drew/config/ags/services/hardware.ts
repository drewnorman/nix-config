import { createState, onCleanup } from "ags"
import GUdev from "gi://GUdev"
import GLib from "gi://GLib"
import Gio from "gi://Gio"
import { batteryIcon, cpuSensor } from "../lib/metrics"
import { listen } from "../lib/bus"

export function read(path: string) {
  try {
    const [, bytes] = GLib.file_get_contents(path)
    return new TextDecoder().decode(bytes).trim()
  } catch {
    return ""
  }
}

function matchingFiles(directory: string, pattern: RegExp) {
  const paths: string[] = []
  try {
    const dir = Gio.File.new_for_path(directory)
    const entries = dir.enumerate_children("standard::name", Gio.FileQueryInfoFlags.NONE, null)
    try {
      for (let entry = entries.next_file(null); entry; entry = entries.next_file(null)) {
        const name = entry.get_name()
        if (pattern.test(name)) paths.push(directory + "/" + name)
      }
    } finally {
      entries.close(null)
    }
  } catch {
    return []
  }
  return paths.sort()
}

export function sensorPath() {
  const zones = matchingFiles("/sys/class/thermal", /^thermal_zone\d+$/)
  return cpuSensor(zones.map((path) => ({ path, type: read(path + "/type") })))
}

export function fanPaths() {
  return matchingFiles("/sys/class/hwmon", /^hwmon\d+$/)
    .filter((path) => read(path + "/name") === "thinkpad")
    .flatMap((path) => matchingFiles(path, /^fan\d+_input$/))
}

function powerState() {
  const dir = "/sys/class/power_supply/"
  const ac = read(dir + "AC/online")
  const capacity = read(dir + "BAT0/capacity")
  return {
    icon: batteryIcon(ac, capacity),
    source: ac === "1" ? "AC" : ac === "0" ? "Battery" : "Unavailable",
    capacity: /^\d+$/.test(capacity) && Number(capacity) <= 100 ? capacity + "%" : "Unavailable",
    status: read(dir + "BAT0/status") || "Unavailable",
  }
}
export const [power, setPower] = createState(powerState())
export const [brightness, setBrightness] = createState<number | null>(null)
function updateBrightness() {
  const dir = "/sys/class/backlight/intel_backlight/"
  const max = Number(read(dir + "max_brightness")),
    level = read(dir + "brightness")
  setBrightness(max > 0 && /^\d+$/.test(level) && Number(level) <= max ? Number(level) / max : null)
}

export const [clockTime, setClockTime] = createState(GLib.DateTime.new_now_local())
export function startHardware() {
  const devices = GUdev.Client.new(["power_supply", "backlight"])
  const change = devices.connect("uevent", (_, _action, device) => {
    if (device.get_subsystem() === "backlight") updateBrightness()
    else setPower(powerState())
  })
  let timer: ReturnType<typeof setTimeout> | undefined
  function tick() {
    setClockTime(GLib.DateTime.new_now_local())
    timer = setTimeout(tick, 60000 - (Date.now() % 60000))
  }
  function refresh() {
    if (timer) clearTimeout(timer)
    tick()
    updateBrightness()
    setPower(powerState())
  }
  refresh()
  listen(
    Gio.DBus.system,
    "org.freedesktop.login1",
    "org.freedesktop.login1.Manager",
    "PrepareForSleep",
    refresh,
  )
  onCleanup(() => {
    devices.disconnect(change)
    if (timer) clearTimeout(timer)
  })
}
