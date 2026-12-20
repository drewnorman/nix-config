import type { PopupProps } from "../types"
import { ToolButton } from "../components/Controls"
import { command, run, sh } from "../lib/commands"
import { createState } from "ags"
import { createPoll } from "ags/time"
import Gtk from "gi://Gtk?version=4.0"

const keepAwakeUnit = "drew-ags-keep-awake.service"
const keepAwakeStatusCommand = `systemctl --user is-active --quiet ${keepAwakeUnit} && printf true || printf false`
const keepAwakeToggleCommand = `if systemctl --user is-active --quiet ${keepAwakeUnit}; then systemctl --user stop ${keepAwakeUnit}; else systemd-run --user --unit=drew-ags-keep-awake --property=Type=exec --property=Description='AGS keep awake inhibitor' --collect systemd-inhibit --what=idle:sleep --who=ags --why='AGS keep awake' sleep infinity; fi`
export function SessionButton({ popup, setPopup }: PopupProps) {
  return <ToolButton name="session" className="session" label="󰍃" popup={popup} setPopup={setPopup} />
}

export function SessionContent() {
  const idle = createPoll("false", 2000, sh(keepAwakeStatusCommand))
  const [pending, setPending] = createState("")
  const toggleIdle = () => run(sh(keepAwakeToggleCommand))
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
        class={idle((enabled) => (enabled === "true" ? "choice active" : "choice"))}
        onClicked={toggleIdle}
      >
        <label label={idle((enabled) => (enabled === "true" ? "Disable keep awake" : "Enable keep awake"))} />
      </button>
      <button onClicked={() => run(command("lock-screen"))}>
        <label label="Lock" />
      </button>
      <button onClicked={() => confirm("reboot", ["systemctl", "reboot"])}>
        <label label={pending((value) => (value === "reboot" ? "Confirm reboot" : "Reboot"))} />
      </button>
      <button class="danger" onClicked={() => confirm("shutdown", ["systemctl", "poweroff"])}>
        <label label={pending((value) => (value === "shutdown" ? "Confirm shutdown" : "Shutdown"))} />
      </button>
    </box>
  )
}
