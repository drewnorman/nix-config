import { brightness } from "../services/hardware"
import { managedGammastep } from "../services/session"
import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { command, run } from "../lib/commands"
import { parseStatus } from "../lib/status"
import { With } from "ags"
import { createPoll } from "ags/time"
import Astal from "gi://Astal?version=4.0"
import Gtk from "gi://Gtk?version=4.0"

export function DisplayButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="display"
      className="display"
      label="󰍹"
      tooltipText={brightness((level) =>
        level === null
          ? "Display · Brightness unavailable"
          : `Display · Brightness ${Math.round(level * 100)}%`,
      )}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

function GammastepStatus() {
  const status = createPoll("{}", 10000, command("gammastep-status"))
  return (
    <Row
      label="Gammastep"
      value={status((raw) => {
        const current = parseStatus(raw)
        if (current.running === undefined) return "Unknown"
        return [
          current.running ? "Running" : "Stopped",
          "Period: " + current.period,
          "Temperature: " + current.temperature,
          "Brightness: " + current.brightness,
        ].join("\n")
      })}
    />
  )
}

export function DisplayContent() {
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
      <box orientation={Gtk.Orientation.VERTICAL} spacing={6}>
        <With value={managedGammastep}>
          {(state) => (state === null ? <GammastepStatus /> : <Row label="Gammastep" value={state} />)}
        </With>
        <button
          sensitive={managedGammastep((state) => state === null)}
          onClicked={() => run(command("gammastep-toggle"))}
        >
          <label label="Toggle Gammastep" />
        </button>
      </box>
    </box>
  )
}
