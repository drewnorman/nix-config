import { createState, onCleanup, With, type Accessor } from "ags"
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import GLib from "gi://GLib"
import { gc } from "system"
import Gtk from "gi://Gtk?version=4.0"
import type { PopupName } from "../types"

export const [anyPopupOpen, setAnyPopupOpen] = createState(false)
export const closePopupCallbacks = new Set<() => void>()
export const closeAllPopups = () => {
  for (const close of closePopupCallbacks) {
    close()
  }
  setAnyPopupOpen(false)
}

// GJS sees small JS wrappers for comparatively large native GTK trees. Collect
// discarded trees in batches at idle, after With has released their scopes.
let discarded = 0
function discardPanel() {
  if (++discarded < 24) return
  discarded = 0
  GLib.idle_add(GLib.PRIORITY_LOW, () => {
    gc()
    return GLib.SOURCE_REMOVE
  })
}

function followTrigger(window: Astal.Window, button: Gtk.Button) {
  const bar = button.get_root()
  if (!(bar instanceof Gtk.Window)) return
  const barSurface = bar.get_surface()
  const panel = window.get_surface()
  if (!barSurface || !panel) return

  // The bar spans this output. Both its button bounds and the layer-shell
  // margins are in logical pixels relative to the same monitor.
  const align = (width: number) => {
    const [ok, bounds] = button.compute_bounds(bar)
    if (!ok || width <= 0) return
    const available = bar.get_width() - bounds.get_x()
    const margin = available >= width ? available - width : available - bounds.get_width()
    const right = Math.max(0, Math.round(Math.min(margin, bar.get_width() - width)))
    if (window.margin_right !== right) window.margin_right = right
  }

  // Start with the natural size, then follow actual allocations as lazy
  // content arrives or the output changes size.
  align(window.measure(Gtk.Orientation.HORIZONTAL, -1)[1])
  const resized = panel.connect("layout", (_, width) => align(width))
  const moved = barSurface.connect_after("layout", () => align(panel.get_width()))
  return () => {
    panel.disconnect(resized)
    barSurface.disconnect(moved)
  }
}

export function PopupWindow({
  name,
  popup,
  connector,
  gdkmonitor,
  getTrigger,
  render,
  register,
}: {
  name: PopupName
  popup: Accessor<PopupName>
  connector: string
  gdkmonitor: Gdk.Monitor
  getTrigger: () => Gtk.Button | null
  render: () => JSX.Element
  register: (window: Astal.Window) => void
}) {
  const visible = popup((active) => active === name)
  const { TOP, RIGHT } = Astal.WindowAnchor
  let unfollow: (() => void) | undefined
  const detach = () => {
    unfollow?.()
    unfollow = undefined
  }
  onCleanup(detach)

  return (
    <window
      $={register}
      visible={visible}
      namespace="drew-top-bar-popup"
      name={`bar-popup-${connector}-${name}`}
      gdkmonitor={gdkmonitor}
      layer={Astal.Layer.OVERLAY}
      exclusivity={Astal.Exclusivity.IGNORE}
      keymode={Astal.Keymode.NONE}
      anchor={TOP | RIGHT}
      margin_top={36}
      onMap={(window: Astal.Window) => {
        const button = getTrigger()
        if (button) unfollow = followTrigger(window, button)
      }}
      onUnmap={detach}
      application={app}
    >
      <box class="popover" orientation={Gtk.Orientation.VERTICAL} spacing={8}>
        <With value={visible} cleanup={discardPanel}>
          {(active) => (active ? render() : null)}
        </With>
      </box>
    </window>
  )
}
