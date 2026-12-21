import { createComputed } from "ags"
import Gtk from "gi://Gtk?version=4.0"
import { Row, ToolButton } from "../components/Controls"
import { closeAllPopups } from "../components/Popups"
import { command, run } from "../lib/commands"
import { changeHistory, changingHistory, recording } from "../services/session"
import type { PopupProps } from "../types"

const status = recording((on) => (on === null ? "Unavailable" : on ? "On" : "Off"))

export function ClipboardButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="clipboard"
      className="clipboard"
      label={recording((on) => (on ? "󰅌" : "󱘛"))}
      tooltipText={status((state) => `Clipboard history · ${state}`)}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function ClipboardContent() {
  const openHistory = () => {
    closeAllPopups()
    void run([...command("clipboard-history"), "pick"])
  }

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Clipboard history" value={status} />
      <box
        orientation={Gtk.Orientation.VERTICAL}
        spacing={6}
        sensitive={createComputed(() => recording() !== null && !changingHistory())}
      >
        <button visible={recording(Boolean)} onClicked={openHistory}>
          <label label="Open history · Alt+V" />
        </button>
        <button visible={recording(Boolean)} onClicked={() => changeHistory("clear")}>
          <label label="Clear history and keep recording" />
        </button>
        <button
          class={recording((on) => (on ? "choice active" : "choice"))}
          onClicked={() => changeHistory(recording() ? "stop" : "start")}
        >
          <label
            label={recording((on) => (on ? "Stop and erase clipboard history" : "Start clipboard history"))}
          />
        </button>
      </box>
      <label class="row-label" label="History can include passwords and private images." />
    </box>
  )
}
