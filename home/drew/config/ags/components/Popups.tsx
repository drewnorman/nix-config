import { createState, With, type Accessor } from "ags"
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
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
  const { TOP, RIGHT } = Astal.WindowAnchor

  return (
    <window
      $={register}
      visible={popup((active: PopupName) => active === name)}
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
        <With value={popup}>{(active: PopupName) => (active === name ? render() : <box />)}</With>
      </box>
    </window>
  )
}
