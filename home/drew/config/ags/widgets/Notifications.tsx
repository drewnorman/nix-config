import { createComputed } from "ags"
import Gtk from "gi://Gtk?version=4.0"
import { Row, ToolButton } from "../components/Controls"
import { actionError, dnd, notificationAction, pending } from "../services/notifications"
import type { PopupProps } from "../types"

const status = dnd((on) => (on === null ? "Unavailable" : on ? "Do Not Disturb" : "Enabled"))

export function NotificationsButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="notifications"
      className={dnd((on) => (on === null ? "notifications unavailable" : "notifications"))}
      label={dnd((on) => (on ? "󰪑" : "󰂜"))}
      tooltipText={status((state) => `Notifications · ${state}`)}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function NotificationsContent() {
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Notifications" value={status} />
      <box
        orientation={Gtk.Orientation.VERTICAL}
        spacing={6}
        sensitive={createComputed(() => dnd() !== null && !pending())}
      >
        <button
          class={dnd((on) => (on ? "choice active" : "choice"))}
          onClicked={() => notificationAction("toggle")}
        >
          <label label={dnd((on) => (on ? "Disable Do Not Disturb" : "Enable Do Not Disturb"))} />
        </button>
        <button onClicked={() => notificationAction("dismiss")}>
          <label label="Dismiss all notifications" />
        </button>
        <button onClicked={() => notificationAction("restore")}>
          <label label="Restore last notification" />
        </button>
      </box>
      <label visible={actionError(Boolean)} label={actionError} />
    </box>
  )
}
