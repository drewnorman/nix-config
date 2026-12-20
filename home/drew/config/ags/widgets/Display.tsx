import type { PopupProps, StatusJson } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { command, run, sh } from "../lib/commands"
import { parseStatus } from "../lib/status"
import { With } from "ags"
import { createPoll } from "ags/time"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"

export function DisplayButton({ popup, setPopup }: PopupProps) {
  return <ToolButton name="display" className="display" label="󰍹" popup={popup} setPopup={setPopup} />
}

export function DisplayContent() {
  const brightness = createPoll(
    "0",
    2000,
    sh(
      "awk '{ cur=$1 } FNR==NR { max=$1; next } END { if (max > 0) printf \"%d\", cur * 100 / max }' /sys/class/backlight/intel_backlight/max_brightness /sys/class/backlight/intel_backlight/brightness",
    ),
  )
  const gammastep = createPoll("{}", 10000, command("gammastep-status"))

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <label class="section-title" xalign={0} label="Brightness" />
      <slider
        widthRequest={260}
        value={brightness((b) => Number(b) / 100)}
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
