import type { PopupProps } from "../types"
import { ToolButton } from "../components/Controls"
import { command, run } from "../lib/commands"
import { createComputed, createState } from "ags"
import { awake, busy, toggleAwake } from "../services/session"
import Gtk from "gi://Gtk?version=4.0"

export function SessionButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="session"
      className="session"
      label="󰍃"
      tooltipText={awake((on) => `Session · Keep awake ${on === null ? "unavailable" : on ? "on" : "off"}`)}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function SessionContent() {
  const [pending, setPending] = createState("")
  const confirm = (action: string, command: string[]) => {
    if (pending() === action) {
      setPending("")
      run(command)
    } else {
      setPending(action)
    }
  }

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <button
        class={awake((enabled) => (enabled ? "choice active" : "choice"))}
        sensitive={createComputed(() => awake() !== null && !busy())}
        onClicked={toggleAwake}
      >
        <label
          label={awake((enabled) =>
            enabled === null
              ? "Keep awake unavailable"
              : enabled
                ? "Disable keep awake"
                : "Enable keep awake",
          )}
        />
      </button>
      <button onClicked={() => run(command("lock-screen"))}>
        <label label="Lock" />
      </button>
      <button class="danger" onClicked={() => confirm("reboot", ["systemctl", "reboot"])}>
        <label label={pending((value) => (value === "reboot" ? "Confirm reboot" : "Reboot"))} />
      </button>
      <button class="danger" onClicked={() => confirm("shutdown", ["systemctl", "poweroff"])}>
        <label label={pending((value) => (value === "shutdown" ? "Confirm shutdown" : "Shutdown"))} />
      </button>
    </box>
  )
}
