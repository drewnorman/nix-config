import { Fragment, createState, onCleanup } from "ags"
import { displays } from "./display-layout"
import app from "ags/gtk4/app"
import Astal from "gi://Astal?version=4.0"
import Gdk from "gi://Gdk?version=4.0"
import type Gtk from "gi://Gtk?version=4.0"
import {
  anyPopupOpen,
  setAnyPopupOpen,
  closeAllPopups,
  closePopupCallbacks,
  PopupWindow,
} from "./components/Popups"
import type { PopupName } from "./types"
import { Workspaces } from "./widgets/Workspaces"
import { TrayButton, TrayContent } from "./widgets/Tray"
import { Clock, ClockContent } from "./widgets/Clock"
import { MicrophoneButton, MicrophoneContent, SpeakerButton, SpeakerContent } from "./widgets/Audio"
import { BluetoothButton, BluetoothContent } from "./widgets/Bluetooth"
import { NetworkButton, NetworkContent } from "./widgets/Network"
import { TailscaleButton, TailscaleContent } from "./widgets/Tailscale"
import { PowerButton, PowerContent } from "./widgets/Power"
import { DisplayButton, DisplayContent } from "./widgets/Display"
import { PerformanceButton, PerformanceContent } from "./widgets/Performance"
import { NotificationsButton, NotificationsContent } from "./widgets/Notifications"
import { ClipboardButton, ClipboardContent } from "./widgets/Clipboard"
import { PresentationButton, PresentationContent } from "./widgets/Presentation"
import { SessionButton, SessionContent } from "./widgets/Session"

const monitorName = (monitor: Gdk.Monitor) => {
  if (monitor.connector) return monitor.connector

  const geometry = monitor.geometry
  const display = displays.find(
    ({ x, y, width, height }) =>
      x === geometry.x && y === geometry.y && width === geometry.width && height === geometry.height,
  )
  return display?.name ?? `${geometry.x},${geometry.y}-${geometry.width}x${geometry.height}`
}

const panels = {
  clock: ClockContent,
  tray: TrayContent,
  speaker: SpeakerContent,
  microphone: MicrophoneContent,
  bluetooth: BluetoothContent,
  network: NetworkContent,
  tailscale: TailscaleContent,
  power: PowerContent,
  display: DisplayContent,
  performance: PerformanceContent,
  notifications: NotificationsContent,
  clipboard: ClipboardContent,
  presentation: PresentationContent,
  session: SessionContent,
} satisfies Record<Exclude<PopupName, "">, () => JSX.Element>
export default function Bar({ gdkmonitor }: { gdkmonitor: Gdk.Monitor }) {
  let win: Astal.Window | null = null
  let clickoutWin: Astal.Window | null = null
  const popupWins = new Array<Astal.Window>()
  const { TOP, LEFT, RIGHT } = Astal.WindowAnchor
  const connector = monitorName(gdkmonitor)
  const [popup, setPopup] = createState<PopupName>("")
  let trigger: Gtk.Button | null = null
  const setActivePopup = (active: PopupName, button?: Gtk.Button) => {
    if (active !== "") closeAllPopups()
    trigger = active ? (button ?? null) : null
    setPopup(active)
    setAnyPopupOpen(active !== "")
  }
  const closePopup = () => setActivePopup("")

  closePopupCallbacks.add(closePopup)

  onCleanup(() => {
    closePopupCallbacks.delete(closePopup)
    if (popup() !== "") closeAllPopups()
    for (const popupWin of popupWins) {
      popupWin.destroy()
    }
    clickoutWin?.destroy()
    win?.destroy()
  })

  for (const name of Object.keys(panels) as Array<keyof typeof panels>) {
    PopupWindow({
      name,
      popup,
      connector,
      gdkmonitor,
      getTrigger: () => trigger,
      render: panels[name],
      register: (window) => popupWins.push(window),
    })
  }
  return (
    <Fragment>
      <window
        $={(self) => (clickoutWin = self as Astal.Window)}
        visible={anyPopupOpen}
        namespace="drew-top-bar-clickout"
        name={`bar-clickout-${connector}`}
        gdkmonitor={gdkmonitor}
        layer={Astal.Layer.TOP}
        exclusivity={Astal.Exclusivity.IGNORE}
        keymode={Astal.Keymode.NONE}
        anchor={TOP | LEFT | RIGHT | Astal.WindowAnchor.BOTTOM}
        application={app}
      >
        <button
          class="clickout"
          hexpand
          vexpand
          widthRequest={gdkmonitor.geometry.width}
          heightRequest={gdkmonitor.geometry.height}
          onClicked={closeAllPopups}
        >
          <label label="" />
        </button>
      </window>
      <window
        $={(self) => (win = self as Astal.Window)}
        visible
        namespace="drew-top-bar"
        name={`bar-${connector}`}
        gdkmonitor={gdkmonitor}
        exclusivity={Astal.Exclusivity.EXCLUSIVE}
        keymode={Astal.Keymode.NONE}
        anchor={TOP | LEFT | RIGHT}
        application={app}
      >
        <centerbox class="bar">
          <box $type="start" class="left" spacing={0}>
            <Workspaces connector={connector} />
          </box>
          <box $type="end" class="right" spacing={0}>
            <TrayButton popup={popup} setPopup={setActivePopup} />
            <ClipboardButton popup={popup} setPopup={setActivePopup} />
            <NotificationsButton popup={popup} setPopup={setActivePopup} />
            <PresentationButton popup={popup} setPopup={setActivePopup} />
            <TailscaleButton popup={popup} setPopup={setActivePopup} />
            <NetworkButton popup={popup} setPopup={setActivePopup} />
            <MicrophoneButton popup={popup} setPopup={setActivePopup} />
            <SpeakerButton popup={popup} setPopup={setActivePopup} />
            <BluetoothButton popup={popup} setPopup={setActivePopup} />
            <DisplayButton popup={popup} setPopup={setActivePopup} />
            <PerformanceButton popup={popup} setPopup={setActivePopup} />
            <SessionButton popup={popup} setPopup={setActivePopup} />
            <PowerButton popup={popup} setPopup={setActivePopup} />
            <Clock popup={popup} setPopup={setActivePopup} />
          </box>
        </centerbox>
      </window>
    </Fragment>
  )
}
