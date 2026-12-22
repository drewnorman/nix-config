import { createState, onCleanup } from "ags"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { call, observe, watchOwner } from "../lib/bus"

const name = "org.freedesktop.Notifications"
const path = "/fr/emersion/Mako"
const iface = "fr.emersion.Mako"
const manual = "do-not-disturb"
export const [dnd, setDnd] = createState<boolean | null>(null)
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
  refresh = observe(
    modes,
    (active) => setDnd(active.includes(manual)),
    () => setDnd(null),
  )
  watchOwner(bus, name, () => {
    setDnd(null)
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
  const current = dnd()
  if (current === null || pending()) return
  setPending(true)
  setActionError("")
  try {
    if (action === "toggle") {
      // Change only the manual mode. Other owners can independently suppress notifications.
      const active = new Set(await modes())
      if (current) active.delete(manual)
      else active.add(manual)
      await mako("SetModes", new GLib.Variant("(as)", [[...active]]))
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
