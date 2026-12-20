import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { sh } from "../lib/commands"
import { createPoll } from "ags/time"
import Gtk from "gi://Gtk?version=4.0"

const powerIcon = createPoll(
  "󰁹",
  10000,
  sh(
    "ac=$(cat /sys/class/power_supply/AC/online 2>/dev/null || printf 0); capacity=$(cat /sys/class/power_supply/BAT0/capacity 2>/dev/null || printf 100); if [ \"$ac\" = 1 ]; then printf '󰚥'; elif [ \"$capacity\" -le 15 ]; then printf '󰁺'; elif [ \"$capacity\" -le 30 ]; then printf '󰁼'; elif [ \"$capacity\" -le 55 ]; then printf '󰁾'; elif [ \"$capacity\" -le 80 ]; then printf '󰂀'; else printf '󰁹'; fi",
  ),
)
export function PowerButton({ popup, setPopup }: PopupProps) {
  return <ToolButton name="power" className="power" label={powerIcon} popup={popup} setPopup={setPopup} />
}

export function PowerContent() {
  const details = createPoll(
    "",
    30000,
    sh(
      "printf 'Status: '; cat /sys/class/power_supply/BAT0/status 2>/dev/null || true; printf 'Capacity: '; cat /sys/class/power_supply/BAT0/capacity 2>/dev/null | sed 's/$/%/' || true",
    ),
  )

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Battery" value={details} />
      <Row
        label="AC"
        value={createPoll(
          "",
          30000,
          sh(
            "cat /sys/class/power_supply/AC/online 2>/dev/null | sed 's/1/connected/;s/0/disconnected/' || true",
          ),
        )}
      />
    </box>
  )
}
