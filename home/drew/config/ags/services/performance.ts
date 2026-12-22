import { createState, onCleanup } from "ags"
import { execAsync } from "ags/process"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import { call, observe } from "../lib/bus"
import { capacity, failedServiceCount, kernelReboot } from "../lib/metrics"

async function failedServices(bus: Gio.DBusConnection) {
  const reply = await call(
    bus,
    "org.freedesktop.systemd1",
    "/org/freedesktop/systemd1",
    "org.freedesktop.systemd1.Manager",
    "ListUnitsByPatterns",
    new GLib.Variant("(asas)", [["failed"], ["*.service"]]),
  )
  return failedServiceCount(reply)?.toString()
}

// /nix, /home and /persist draw from the same pool as /.
function storageUsage(cancel: Gio.Cancellable) {
  const root = Gio.File.new_for_path("/")
  const fields = ["filesystem::used", "filesystem::size"]
  return new Promise<string | undefined>((resolve, reject) => {
    root.query_filesystem_info_async(fields.join(","), GLib.PRIORITY_DEFAULT, cancel, (_, result) => {
      try {
        const info = root.query_filesystem_info_finish(result)
        if (!fields.every((key) => info.has_attribute(key))) return resolve(undefined)
        resolve(capacity(info.get_attribute_uint64(fields[0]), info.get_attribute_uint64(fields[1])))
      } catch (error) {
        reject(error)
      }
    })
  })
}

export function watchHealth() {
  // Refresh together, but allow each result to arrive or fail independently.
  const cancel = new Gio.Cancellable()
  const checks: Array<() => void> = []
  function metric(probe: () => Promise<string | undefined>) {
    const [value, setValue] = createState("…")
    const publish = (result?: string) => setValue(result ?? "Unavailable")
    checks.push(observe(probe, publish, () => publish()))
    return value
  }
  const health = {
    storage: metric(() => storageUsage(cancel)),
    system: metric(async () => failedServices(Gio.DBus.system)),
    user: metric(async () => failedServices(Gio.DBus.session)),
    kernel: metric(async () =>
      kernelReboot(
        await execAsync(["realpath", "-e", "/run/booted-system/kernel", "/run/current-system/kernel"]),
      ),
    ),
  }
  const timer = setInterval(() => checks.forEach((refresh) => refresh()), 30000)
  onCleanup(() => {
    clearInterval(timer)
    cancel.cancel()
  })
  return health
}
