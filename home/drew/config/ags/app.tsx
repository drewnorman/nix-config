import { startNotifications } from "./services/notifications"
import { startHardware } from "./services/hardware"
import { startSessionStatus } from "./services/session"
import { startNetwork } from "./services/network"
import { startSway } from "./services/sway"
import { createRoot, onCleanup } from "ags"
import app from "ags/gtk4/app"
import Gdk from "gi://Gdk?version=4.0"
import style from "./style.scss"
import Bar from "./Bar"
import { startBarStatus } from "./services/status"

function activeMonitors(monitors: Array<Gdk.Monitor>) {
  const byConnector = new Map<string | Gdk.Monitor, Gdk.Monitor>()
  for (const monitor of monitors) {
    if (monitor.is_valid()) {
      byConnector.set(monitor.connector || monitor, monitor)
    }
  }
  return Array.from(byConnector.values())
}

app.start({
  css: style,
  gtkTheme: "Adwaita",
  main() {
    startBarStatus()
    startHardware()
    startNotifications()
    startSessionStatus()
    startSway()
    startNetwork()

    // Each live monitor owns the reactive scope for its bar and popup windows.
    const bars = new Map<Gdk.Monitor, () => void>()
    const refreshMonitors = () => {
      const monitors = new Set(activeMonitors(app.monitors))
      for (const [monitor, dispose] of bars) {
        if (monitors.has(monitor)) continue
        dispose()
        bars.delete(monitor)
      }
      for (const monitor of monitors) {
        if (bars.has(monitor)) continue
        bars.set(
          monitor,
          createRoot((dispose) => {
            Bar({ gdkmonitor: monitor })
            return dispose
          }),
        )
      }
    }

    let refresh: ReturnType<typeof setTimeout> | null = null
    const changed = app.connect("notify::monitors", () => {
      // Wayland can announce an output before its connector and geometry arrive.
      if (refresh) clearTimeout(refresh)
      refresh = setTimeout(() => {
        refresh = null
        refreshMonitors()
      }, 50)
    })
    onCleanup(() => {
      app.disconnect(changed)
      if (refresh) clearTimeout(refresh)
      for (const dispose of bars.values()) dispose()
      bars.clear()
    })
    refreshMonitors()
  },
})
