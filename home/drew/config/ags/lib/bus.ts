import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { onCleanup } from "ags"

export function call(
  bus: Gio.DBusConnection,
  name: string,
  path: string,
  iface: string,
  method: string,
  args: GLib.Variant | null = null,
  flags = Gio.DBusCallFlags.NONE,
): Promise<unknown> {
  return new Promise((resolve, reject) => {
    bus.call(name, path, iface, method, args, null, flags, 4000, null, (_, res) => {
      try {
        resolve(bus.call_finish(res).recursiveUnpack())
      } catch (e) {
        reject(e)
      }
    })
  })
}

// Collapse bursts into one read. Only the newest request can update a live widget.
export function observe<T>(read: () => Promise<T>, publish: (v: T) => void, failed: (e: unknown) => void) {
  let generation = 0
  let timer: ReturnType<typeof setTimeout> | undefined
  let stopped = false
  function refresh() {
    if (stopped || timer) return
    const request = ++generation
    timer = setTimeout(() => {
      timer = undefined
      void read().then(
        (value) => {
          if (request === generation) publish(value)
        },
        (error) => {
          if (request === generation) failed(error)
        },
      )
    }, 100)
  }
  onCleanup(() => {
    stopped = true
    generation++
    if (timer) clearTimeout(timer)
  })
  refresh()
  return refresh
}

export function listen(
  bus: Gio.DBusConnection,
  name: string,
  iface: string,
  signal: string,
  refresh: () => void,
  filter: string | null = null,
) {
  const id = bus.signal_subscribe(name, iface, signal, null, filter, Gio.DBusSignalFlags.NONE, refresh)
  onCleanup(() => bus.signal_unsubscribe(id))
}

export function watchOwner(bus: Gio.DBusConnection, name: string, refresh: () => void) {
  listen(bus, "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged", refresh, name)
}
