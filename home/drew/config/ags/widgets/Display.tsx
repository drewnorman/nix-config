import { brightness } from "../services/hardware"
import type { PopupProps, StatusJson } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { command, run } from "../lib/commands"
import { parseStatus } from "../lib/status"
import { With } from "ags"
import { createPoll } from "ags/time"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"

export function DisplayButton({ popup, setPopup }: PopupProps) {
  return <ToolButton name="display" className="display" label="󰍹" popup={popup} setPopup={setPopup} />
}

export function DisplayContent() {
  const gammastep = createPoll("{}", 10000, command("gammastep-status"))

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <label class="section-title" xalign={0} label="Brightness" />
      <slider
        widthRequest={260}
        sensitive={brightness((b) => b !== null)}
        value={brightness((b) => b ?? 0)}
        onChangeValue={({ value }: Astal.Slider) =>
          void run(["brightnessctl", "set", `${Math.round(value * 100)}%`])
        }
      />
      <With value={gammastep(parseStatus)}>
        {(status: StatusJson) => (
          <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
            <Row
              label="Gammastep"
              value={
                status.running === undefined
                  ? "Unknown"
                  : [
                      status.running ? "Running" : "Stopped",
                      "Period: " + status.period,
                      "Temperature: " + status.temperature,
                      "Brightness: " + status.brightness,
                    ].join("\n")
              }
            />
            <button onClicked={() => run(command("gammastep-toggle"))}>
              <label label="Toggle Gammastep" />
            </button>
          </box>
        )}
      </With>
    </box>
  )
}
