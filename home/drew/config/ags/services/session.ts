import { createComputed, createState, onCleanup } from "ags"
import { execAsync } from "ags/process"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { call, listen, observe, watchOwner } from "../lib/bus"
import { command, run } from "../lib/commands"
import { presentationSuppressed } from "./notifications"

const unit = "drew-ags-keep-awake.service"
const clipboardUnit = "drew-clipboard.service"
const presentationUnit = "drew-presentation.service"
const gammaUnit = "gammastep.service"
const services = [unit, clipboardUnit, presentationUnit, gammaUnit]
const name = "org.freedesktop.systemd1"
const manager = name + ".Manager"
const path = "/org/freedesktop/systemd1"
export const [awake, setAwake] = createState<boolean | null>(null)
export const [busy, setBusy] = createState(false)

export const [recording, setRecording] = createState<boolean | null>(null)
export const [changingHistory, setChangingHistory] = createState(false)

type PresentationUnits = { mode: string; gamma: string; restore: boolean; suppress: boolean }
type Presentation = {
  status: string
  action?: "start" | "stop" | "recover"
  warning?: string
}
const [units, setUnits] = createState<PresentationUnits | null | undefined>(undefined)
const [changing, setChanging] = createState<"command" | "refresh" | null>(null)
export const [presentationError, setPresentationError] = createState("")
let refresh: () => void

export const presentation = createComputed<Presentation>(() => {
  const current = units()
  const muted = presentationSuppressed()
  if (current === undefined) return { status: "Checking…" }
  if (!current) return { status: "Unavailable", warning: "Session status unavailable" }
  const { mode, gamma, restore } = current
  if (changing() || ["activating", "deactivating", "reloading"].includes(mode)) return { status: "Changing…" }
  if (mode === "active") {
    const issues = []
    if (!muted) issues.push(muted === null ? "Mako unavailable" : "Notification suppression lost")
    if (gamma !== "inactive") issues.push("Gammastep is " + gamma)
    if (issues.length) return { status: "Protection incomplete", action: "stop", warning: issues.join("\n") }
    return { status: "Active", action: "stop" }
  }
  if (mode === "failed" || muted || restore || current.suppress)
    return { status: "Recovery needed", action: "recover", warning: "Presentation settings may still apply" }
  if (muted === null || !["active", "inactive"].includes(gamma))
    return { status: muted === null ? "Mako unavailable" : "Gammastep is " + gamma }
  return { status: "Off", action: "start" }
})

// Show only the unit state while the normal Gammastep controls are suspended.
export const managedGammastep = createComputed(() => {
  const current = units()
  if (!current) return "Unknown"
  if (!changing() && current.mode === "inactive" && !current.restore && !current.suppress) return null
  if (current.gamma === "active") return "Running"
  if (current.gamma === "inactive") return current.restore ? "Paused for presentation" : "Stopped"
  return current.gamma
})

export async function changePresentation() {
  const { action } = presentation()
  if (!action) return
  setChanging("command")
  setPresentationError("")
  try {
    await execAsync([...command("presentation-mode"), action])
  } catch {
    setPresentationError(`Could not ${action} presentation mode`)
  } finally {
    // Keep the control disabled until the post-command state has arrived.
    setChanging("refresh")
    refresh()
  }
}

export function startSessionStatus() {
  const bus = Gio.DBus.session
  function publish(value: PresentationUnits | null) {
    setUnits(value)
    if (changing() === "refresh") setChanging(null)
  }
  refresh = observe(
    async () => {
      const result = await call(
        bus,
        name,
        path,
        manager,
        "ListUnitsByPatterns",
        new GLib.Variant("(asas)", [[], services]),
      )
      if (!Array.isArray(result) || !Array.isArray(result[0])) throw Error("Invalid unit state")
      const states = new Map<string, string>()
      for (const row of result[0]) {
        if (!Array.isArray(row) || typeof row[3] !== "string") throw Error("Invalid unit state")
        states.set(row[0], row[3])
      }
      return states
    },
    (states) => {
      const state = (id: string) => states.get(id) ?? "inactive"
      const running = (id: string) => ["activating", "active", "reloading"].includes(state(id))
      setAwake(running(unit))
      setRecording(running(clipboardUnit))
      const marker = (file: string) =>
        GLib.file_test(GLib.get_user_runtime_dir() + "/drew-presentation/" + file, GLib.FileTest.EXISTS)
      publish({
        mode: state(presentationUnit),
        gamma: state(gammaUnit),
        restore: marker("restore-gammastep"),
        suppress: marker("suppress"),
      })
    },
    () => {
      setAwake(null)
      setRecording(null)
      publish(null)
    },
  )
  for (const service of services) {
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
