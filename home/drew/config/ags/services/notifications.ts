import { createState, onCleanup } from "ags"
import { execAsync } from "ags/process"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { call, observe, watchOwner } from "../lib/bus"
import { command } from "../lib/commands"

const name = "org.freedesktop.Notifications"
const path = "/fr/emersion/Mako"
const iface = "fr.emersion.Mako"
const manual = "do-not-disturb"
const presentation = "drew-presentation"
const [activeModes, setActiveModes] = createState<string[] | null>(null)
export const manualDnd = activeModes((modes) => modes?.includes(manual) ?? null)
export const presentationSuppressed = activeModes((modes) => modes?.includes(presentation) ?? null)
export const suppressed = activeModes(
  (modes) => modes && (modes.includes(manual) || modes.includes(presentation)),
)
export const [pending, setPending] = createState(false)
export const [actionError, setActionError] = createState("")
let refresh: () => void

function mako(method: string, args: GLib.Variant | null = null) {
  return call(Gio.DBus.session, name, path, iface, method, args, Gio.DBusCallFlags.NO_AUTO_START)
}

async function modes() {
  const result = await mako("ListModes")
  if (!Array.isArray(result) || !Array.isArray(result[0]) || !result[0].every((m) => typeof m === "string"))
    throw Error("Invalid Mako modes")
  return result[0] as string[]
}

export function startNotifications() {
  const bus = Gio.DBus.session
  refresh = observe<string[]>(modes, setActiveModes, () => setActiveModes(null))
  watchOwner(bus, name, () => {
    setActiveModes(null)
    setActionError("")
    refresh()
  })
  // Mako invalidates Modes separately from its notification contents.
  const id = bus.signal_subscribe(
    name,
    "org.freedesktop.DBus.Properties",
    "PropertiesChanged",
    path,
    iface,
    Gio.DBusSignalFlags.NONE,
    (_bus, _sender, _path, _iface, _signal, params) => {
      const [, changed, invalidated] = params.deepUnpack() as [string, object, string[]]
      if ("Modes" in changed || invalidated.includes("Modes")) refresh()
    },
  )
  onCleanup(() => bus.signal_unsubscribe(id))
}

export async function notificationAction(action: "toggle" | "dismiss" | "restore") {
  const current = manualDnd()
  if (current === null || pending()) return
  setPending(true)
  setActionError("")
  try {
    if (action === "toggle") {
      // Both mode owners use the same lock. Confirm the displayed state before allowing another click.
      await execAsync([...command("presentation-mode"), current ? "dnd-off" : "dnd-on"])
      const active = await modes()
      setActiveModes(active)
      if (active.includes(manual) === current) throw Error("Manual DND change was not confirmed")
    } else if (action === "dismiss") {
      await mako("DismissNotifications", new GLib.Variant("(a{sv})", [{ all: new GLib.Variant("b", true) }]))
    } else {
      await mako("RestoreNotification")
    }
  } catch {
    setActionError("Notification action failed")
  } finally {
    refresh()
    setPending(false)
  }
}
