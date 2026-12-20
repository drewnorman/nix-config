import { createState, onCleanup } from "ags"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { call, listen, observe, watchOwner } from "../lib/bus"
import { run } from "../lib/commands"

const unit = "drew-ags-keep-awake.service"
const name = "org.freedesktop.systemd1"
const manager = name + ".Manager"
const path = "/org/freedesktop/systemd1"
export const [awake, setAwake] = createState<boolean | null>(null)
export const [busy, setBusy] = createState(false)

export function startKeepAwake() {
  const bus = Gio.DBus.session
  const refresh = observe(
    async () => {
      const result = await call(
        bus,
        name,
        path,
        manager,
        "ListUnitsByPatterns",
        new GLib.Variant("(asas)", [[], [unit]]),
      )
      if (!Array.isArray(result) || !Array.isArray(result[0])) throw Error("Invalid unit state")
      return result[0].some(
        (row) => Array.isArray(row) && row[0] === unit && ["activating", "active"].includes(row[3]),
      )
    },
    (v) => setAwake(v),
    () => setAwake(null),
  )
  for (const signal of ["UnitNew", "UnitRemoved"]) listen(bus, name, manager, signal, refresh, unit)
  const changes = bus.signal_subscribe(
    name,
    "org.freedesktop.DBus.Properties",
    "PropertiesChanged",
    path + "/unit/drew_2dags_2dkeep_2dawake_2eservice",
    name + ".Unit",
    Gio.DBusSignalFlags.NONE,
    refresh,
  )
  const subscribe = () => void call(bus, name, path, manager, "Subscribe").then(refresh, refresh)
  watchOwner(bus, name, subscribe)
  subscribe()
  onCleanup(() => {
    bus.signal_unsubscribe(changes)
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
