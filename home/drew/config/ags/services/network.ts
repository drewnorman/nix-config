import Gio from "gi://Gio"
import { createState, onCleanup } from "ags"
import { call, listen, observe, watchOwner } from "../lib/bus"
import { activeStation, linkStatus, wifiStatus } from "../lib/network"
import { record } from "../lib/status"

const networkd = "org.freedesktop.network1"
const iwd = "net.connman.iwd"
const manager = "org.freedesktop.DBus.ObjectManager"
const properties = "org.freedesktop.DBus.Properties"
const unavailable = { icon: "󰤭", medium: "Unavailable", status: "Unavailable" }
export const [link, setLink] = createState(unavailable)
export function startNetwork() {
  const bus = Gio.DBus.system
  const refresh = observe(
    async () => {
      const reply = await call(bus, networkd, "/org/freedesktop/network1", networkd + ".Manager", "Describe")
      if (!Array.isArray(reply) || typeof reply[0] !== "string") throw Error("Invalid network status")
      return linkStatus(reply[0])
    },
    (value) => setLink(value),
    (error) => {
      setLink(unavailable)
      console.warn("Network state unavailable", error)
    },
  )
  listen(bus, networkd, properties, "PropertiesChanged", refresh)
  watchOwner(bus, networkd, refresh)
}

const noWifi = { path: "", ssid: "Unavailable", signal: "Unavailable", scanning: false, networks: [] }
export function watchWifi() {
  const bus = Gio.DBus.system
  const [wifi, setWifi] = createState<ReturnType<typeof wifiStatus>>(noWifi)
  const refresh = observe(
    async () => {
      const result = await call(bus, iwd, "/", manager, "GetManagedObjects")
      if (!Array.isArray(result) || !record(result[0])) throw Error("Invalid iwd object list")
      const objects = result[0],
        path = activeStation(objects)
      if (!path) return noWifi
      const reply = await call(bus, iwd, path, iwd + ".Station", "GetOrderedNetworks")
      return wifiStatus(objects, path, Array.isArray(reply) ? reply[0] : null)
    },
    (value) => setWifi(value),
    (error) => {
      setWifi(noWifi)
      console.warn("Wi-Fi unavailable", error)
    },
  )
  listen(bus, iwd, properties, "PropertiesChanged", refresh)
  for (const event of ["InterfacesAdded", "InterfacesRemoved"]) listen(bus, iwd, manager, event, refresh)
  watchOwner(bus, iwd, refresh)
  // Signal level can change without an iwd property notification.
  const timer = setInterval(refresh, 10000)
  onCleanup(() => clearInterval(timer))
  async function scan() {
    const { path, scanning } = wifi()
    if (!path || scanning) return
    try {
      await call(bus, iwd, path, iwd + ".Station", "Scan")
      refresh()
    } catch (error) {
      console.warn("Wi-Fi scan failed", error)
    }
  }
  return { wifi, scan }
}
