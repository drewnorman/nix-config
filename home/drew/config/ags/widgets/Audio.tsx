import type { AudioDevice, PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { run, sh } from "../lib/commands"
import { parseArray } from "../lib/status"
import { For, createBinding } from "ags"
import { createPoll } from "ags/time"
import Astal from "gi://Astal?version=4.0"
import AstalWp from "gi://AstalWp"
import Gtk from "gi://Gtk?version=4.0"

const defaultSinkCommand =
  'wpctl inspect @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk -F \' = \' \'/node.description|node.nick|node.name/ { gsub(/^"|"$/, "", $2); print $2; found=1; exit } END { if (!found) printf "Unknown" }\''
const defaultSourceCommand =
  'wpctl inspect @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | awk -F \' = \' \'/node.description|node.nick|node.name/ { gsub(/^"|"$/, "", $2); print $2; found=1; exit } END { if (!found) printf "Unknown" }\''
export function AudioButton({ popup, setPopup }: PopupProps) {
  const wp = AstalWp.get_default()
  const volume = wp ? createBinding(wp, "defaultSpeaker", "volume") : null
  const muted = wp ? createBinding(wp, "defaultSpeaker", "mute") : null
  const label = volume
    ? volume((value) => {
        if (muted?.()) return "󰖁"
        if (value == null || value < 0.34) return "󰕿"
        if (value < 0.67) return "󰖀"
        return "󰕾"
      })
    : "󰕾"

  return <ToolButton name="audio" className="audio" label={label} popup={popup} setPopup={setPopup} />
}

export function AudioContent() {
  const wp = AstalWp.get_default()
  const speaker = wp?.defaultSpeaker
  const defaultSpeaker = wp ? createBinding(wp, "defaultSpeaker") : null
  const defaultMicrophone = wp ? createBinding(wp, "defaultMicrophone") : null
  const sinks = createPoll(
    "[]",
    2000,
    sh(
      'default=$(pactl get-default-sink 2>/dev/null || true); pactl -f json list sinks 2>/dev/null | jq -c --arg default "$default" \'[.[] | select(.name != null) | {name, description: (.description // .properties["device.description"] // .name), active: (.name == $default)}]\'',
    ),
  )
  const sources = createPoll(
    "[]",
    2000,
    sh(
      'default=$(pactl get-default-source 2>/dev/null || true); pactl -f json list sources 2>/dev/null | jq -c --arg default "$default" \'[.[] | select(.name != null) | select((.name | endswith(".monitor")) | not) | {name, description: (.description // .properties["device.description"] // .name), active: (.name == $default)}]\'',
    ),
  )

  const outputMute = createPoll(
    "no",
    500,
    sh(
      "wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -q '\\[MUTED\\]' && printf yes || printf no",
    ),
  )
  const inputMute = createPoll(
    "no",
    500,
    sh(
      "wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | grep -q '\\[MUTED\\]' && printf yes || printf no",
    ),
  )
  const defaultSink = createPoll("Unknown", 2000, sh(defaultSinkCommand))
  const defaultSource = createPoll("Unknown", 2000, sh(defaultSourceCommand))
  const defaultSinkLabel = defaultSpeaker
    ? defaultSpeaker((device: any) => device?.description || defaultSink())
    : defaultSink
  const defaultSourceLabel = defaultMicrophone
    ? defaultMicrophone((device: any) => device?.description || defaultSource())
    : defaultSource
  const speakerVolume = speaker ? createBinding(speaker, "volume") : 0

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <label class="section-title" xalign={0} label="Output" />
      <box spacing={8}>
        <button
          class={outputMute((mute) => (mute === "yes" ? "choice active" : "choice"))}
          onClicked={() => run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])}
        >
          <label label="Mute" />
        </button>
        <slider
          hexpand
          widthRequest={220}
          value={speakerVolume as any}
          onChangeValue={({ value }: Astal.Slider) => speaker?.set_volume(value)}
        />
      </box>
      <Row label="Default" value={defaultSinkLabel} valueMaxWidthChars={32} />
      <For each={sinks((raw) => parseArray<AudioDevice>(raw))}>
        {(sink: AudioDevice) => (
          <button
            class={sink.active ? "choice active" : "choice"}
            onClicked={() => run(["pactl", "set-default-sink", sink.name])}
          >
            <label
              xalign={0}
              ellipsize={3}
              maxWidthChars={34}
              label={`${sink.active ? "* " : ""}${sink.description}`}
            />
          </button>
        )}
      </For>

      <label class="section-title" xalign={0} label="Input" />
      <box spacing={8}>
        <button
          class={inputMute((mute) => (mute === "yes" ? "choice active" : "choice"))}
          onClicked={() => run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])}
        >
          <label label="Mute" />
        </button>
      </box>
      <Row label="Default" value={defaultSourceLabel} valueMaxWidthChars={32} />
      <For each={sources((raw) => parseArray<AudioDevice>(raw))}>
        {(source: AudioDevice) => (
          <button
            class={source.active ? "choice active" : "choice"}
            onClicked={() => run(["pactl", "set-default-source", source.name])}
          >
            <label
              xalign={0}
              ellipsize={3}
              maxWidthChars={34}
              label={`${source.active ? "* " : ""}${source.description}`}
            />
          </button>
        )}
      </For>
    </box>
  )
}
