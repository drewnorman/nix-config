import { createState, With, type Accessor } from "ags"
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

export function PopupWindow({
  name,
  popup,
  connector,
  gdkmonitor,
  render,
  register,
}: {
  name: PopupName
  popup: Accessor<PopupName>
  connector: string
  gdkmonitor: Gdk.Monitor
  render: () => JSX.Element
  register: (window: Astal.Window) => void
}) {
  const visible = popup((active) => active === name)
  const { TOP, RIGHT } = Astal.WindowAnchor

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
      margin_right={18}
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
