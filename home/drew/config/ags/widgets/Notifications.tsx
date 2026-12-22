import { createComputed } from "ags"
import Gtk from "gi://Gtk?version=4.0"
import { Row, ToolButton } from "../components/Controls"
import {
  actionError,
  manualDnd,
  notificationAction,
  pending,
  presentationSuppressed,
  suppressed,
} from "../services/notifications"
import type { PopupProps } from "../types"

const status = createComputed(() => {
  const manual = manualDnd()
  if (manual === null) return "Unavailable"
  if (presentationSuppressed()) return manual ? "Presentation mode + DND" : "Presentation mode"
  return manual ? "Do Not Disturb" : "Enabled"
})

export function NotificationsButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="notifications"
      className={suppressed((on) => (on === null ? "notifications unavailable" : "notifications"))}
      label={suppressed((on) => (on ? "󰪑" : "󰂜"))}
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
        sensitive={createComputed(() => manualDnd() !== null && !pending())}
      >
        <button
          class={manualDnd((on) => (on ? "choice active" : "choice"))}
          onClicked={() => notificationAction("toggle")}
        >
          <label label={manualDnd((on) => (on ? "Disable Do Not Disturb" : "Enable Do Not Disturb"))} />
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
