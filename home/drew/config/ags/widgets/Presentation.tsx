import type { PopupProps } from "../types"
import { Row, ToolButton } from "../components/Controls"
import { changePresentation, managedGammastep, presentation, presentationError } from "../services/session"
import { suppressed } from "../services/notifications"
import Gtk from "gi://Gtk?version=4.0"

export function PresentationButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="presentation"
      className={presentation((p) => (p.warning ? "presentation warning" : "presentation"))}
      label={presentation((p) => (p.warning ? "󰀪" : p.action === "stop" ? "󰐯" : "󱠍"))}
      tooltipText={presentation(
        (p) => "Presentation mode · " + p.status + (p.warning ? "\n" + p.warning : ""),
      )}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function PresentationContent() {
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Presentation mode" value={presentation((p) => p.status)} />
      <box orientation={Gtk.Orientation.VERTICAL} visible={presentation((p) => p.action === "stop")}>
        <Row
          label="Notifications"
          value={suppressed((on) => (on === null ? "Unavailable" : on ? "Suppressed" : "Enabled"))}
        />
        <Row label="Gammastep" value={managedGammastep((state) => state ?? "Unknown")} />
        <label label="Automatic locking paused" />
      </box>
      <button
        class={presentation((p) => (p.action === "stop" ? "choice active" : "choice"))}
        sensitive={presentation((p) => !!p.action)}
        onClicked={changePresentation}
      >
        <label
          label={presentation((p) => {
            if (p.action === "recover") return "Recover presentation mode"
            if (p.action === "stop") return "Disable presentation mode"
            return "Enable presentation mode"
          })}
        />
      </button>
      <label
        class="warning"
        visible={presentation((p) => !!p.warning)}
        label={presentation((p) => p.warning ?? "")}
      />
      <label class="warning" visible={presentationError(Boolean)} label={presentationError} />
    </box>
  )
}
