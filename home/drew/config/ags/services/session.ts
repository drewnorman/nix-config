import { createState, onCleanup } from "ags"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { call, listen, observe, watchOwner } from "../lib/bus"
import { command, run } from "../lib/commands"

const unit = "drew-ags-keep-awake.service"
const clipboardUnit = "drew-clipboard.service"
const name = "org.freedesktop.systemd1"
const manager = name + ".Manager"
const path = "/org/freedesktop/systemd1"
export const [awake, setAwake] = createState<boolean | null>(null)
export const [busy, setBusy] = createState(false)

export const [recording, setRecording] = createState<boolean | null>(null)
export const [changingHistory, setChangingHistory] = createState(false)

export function startSessionStatus() {
  const bus = Gio.DBus.session
  const refresh = observe(
    async () => {
      const result = await call(
        bus,
        name,
        path,
        manager,
        "ListUnitsByPatterns",
        new GLib.Variant("(asas)", [[], [unit, clipboardUnit]]),
      )
      if (!Array.isArray(result) || !Array.isArray(result[0])) throw Error("Invalid unit state")
      const running = new Set(
        result[0]
          .filter((row) => Array.isArray(row) && ["activating", "active", "reloading"].includes(row[3]))
          .map((row) => row[0]),
      )
      return running
    },
    (running) => {
      setAwake(running.has(unit))
      setRecording(running.has(clipboardUnit))
    },
    () => {
      setAwake(null)
      setRecording(null)
    },
  )
  for (const service of [unit, clipboardUnit]) {
    for (const signal of ["UnitNew", "UnitRemoved"]) listen(bus, name, manager, signal, refresh, service)
    const changes = bus.signal_subscribe(
      name,
      "org.freedesktop.DBus.Properties",
      "PropertiesChanged",
      path + "/unit/" + service.replaceAll("-", "_2d").replaceAll(".", "_2e"),
      name + ".Unit",
      Gio.DBusSignalFlags.NONE,
      refresh,
    )
    onCleanup(() => bus.signal_unsubscribe(changes))
  }
  const subscribe = () => void call(bus, name, path, manager, "Subscribe").then(refresh, refresh)
  watchOwner(bus, name, subscribe)
  subscribe()
  onCleanup(() => {
    void call(bus, name, path, manager, "Unsubscribe").catch(() => {})
  })
}
export async function toggleAwake() {
  if (busy() || awake() === null) return
  setBusy(true)
  try {
    await run(
      awake()
        ? ["systemctl", "--user", "stop", unit]
        : [
            "systemd-run",
            "--user",
            "--unit=" + unit,
            "--property=Type=exec",
            "--property=Description=AGS keep awake inhibitor",
            "--collect",
            "systemd-inhibit",
            "--what=idle:sleep",
            "--who=ags",
            "--why=AGS keep awake",
            "sleep",
            "infinity",
          ],
    )
  } finally {
    setBusy(false)
  }
}

export async function changeHistory(action: "start" | "stop" | "clear") {
  if (changingHistory() || recording() === null) return
  setChangingHistory(true)
  try {
    await run([...command("clipboard-history"), action])
  } finally {
    setChangingHistory(false)
  }
}
