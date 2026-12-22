import { For, createBinding, createComputed } from "ags"
import Astal from "gi://Astal?version=4.0"
import Wp from "gi://AstalWp"
import Gtk from "gi://Gtk?version=4.0"
import { ToolButton, Row } from "../components/Controls"
import type { PopupProps } from "../types"

const wp = Wp.get_default()
const output = createBinding(wp, "defaultSpeaker", "description")
const input = createBinding(wp, "defaultMicrophone", "description")
const volume = createBinding(wp, "defaultSpeaker", "volume")
const micVolume = createBinding(wp, "defaultMicrophone", "volume")
const muted = createBinding(wp, "defaultSpeaker", "mute")
const micMuted = createBinding(wp, "defaultMicrophone", "mute")

const outputName = output((d) => (d ? deviceLabel(wp.defaultSpeaker, d) : "Unavailable"))
const inputName = input((d) => (d ? deviceLabel(wp.defaultMicrophone, d) : "Unavailable"))

function status(level: number, isMuted: boolean) {
  return `${Math.round(level * 100)}% · ${isMuted ? "Muted" : "Unmuted"}`
}

export function SpeakerButton({ popup, setPopup }: PopupProps) {
  const label = createComputed(() => {
    const level = volume() ?? 0
    return muted() ? "󰖁" : level < 0.34 ? "󰕿" : level < 0.67 ? "󰖀" : "󰕾"
  })
  return (
    <ToolButton
      name="speaker"
      className="speaker"
      label={label}
      tooltipText={createComputed(() =>
        output()
          ? `Audio output · ${outputName()} · ${status(volume(), muted())}`
          : "Audio output · Unavailable",
      )}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function MicrophoneButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="microphone"
      className="microphone"
      label={micMuted((m) => (m ? "󰍭" : "󰍬"))}
      tooltipText={createComputed(() =>
        input()
          ? `Audio input · ${inputName()} · ${status(micVolume(), micMuted())}`
          : "Audio input · Unavailable",
      )}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

// ALSA descriptions can fill the entire row with the same chipset prefix.
function deviceLabel(device: Wp.Endpoint, description: string) {
  if (description.length <= 32) return description
  return device.get_pw_property("node.nick")?.trim() || description
}

// Astal's name can be a stream label or null even when node.name identifies a monitor.
function isMicrophone(device: Wp.Endpoint) {
  return !device.get_pw_property("node.name")?.endsWith(".monitor") && !device.name?.endsWith(".monitor")
}

function DeviceChoice({ device }: { device: Wp.Endpoint }) {
  const selected = createBinding(device, "isDefault")
  const description = createBinding(device, "description")
  const name = createBinding(device, "name")
  const fullName = createComputed(() => description() || name() || "Unknown")
  return (
    <button
      class={selected((s) => (s ? "choice active" : "choice"))}
      tooltipText={fullName}
      onClicked={() => device.set_is_default(true)}
    >
      <label
        xalign={0}
        ellipsize={3}
        maxWidthChars={34}
        label={createComputed(() => (selected() ? "* " : "") + deviceLabel(device, fullName()))}
      />
    </button>
  )
}

export function SpeakerContent() {
  const speakers = createBinding(wp, "audio", "speakers")
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <label class="section-title" xalign={0} label="Output" />
      <box spacing={8}>
        <button
          class={muted((m) => (m ? "choice active" : "choice"))}
          sensitive={output(Boolean)}
          onClicked={() => {
            const device = wp.defaultSpeaker
            if (device) device.set_mute(!device.mute)
          }}
        >
          <label label="Mute" />
        </button>
        <slider
          hexpand
          widthRequest={220}
          sensitive={output(Boolean)}
          value={volume((v) => v ?? 0)}
          onChangeValue={({ value }: Astal.Slider) => wp.defaultSpeaker?.set_volume(value)}
        />
      </box>
      <Row label="Default" value={outputName} valueMaxWidthChars={32} />
      <For each={speakers((list) => list ?? [])}>
        {(device: Wp.Endpoint) => <DeviceChoice device={device} />}
      </For>
    </box>
  )
}

export function MicrophoneContent() {
  const microphones = createBinding(wp, "audio", "microphones")
  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <label class="section-title" xalign={0} label="Input" />
      <box spacing={8}>
        <button
          class={micMuted((m) => (m ? "choice active" : "choice"))}
          sensitive={input(Boolean)}
          onClicked={() => {
            const device = wp.defaultMicrophone
            if (device) device.set_mute(!device.mute)
          }}
        >
          <label label="Mute" />
        </button>
        <slider
          hexpand
          widthRequest={220}
          sensitive={input(Boolean)}
          value={micVolume((v) => v ?? 0)}
          onChangeValue={(_slider: Astal.Slider, _scroll: Gtk.ScrollType, value: number) =>
            wp.defaultMicrophone?.set_volume(Math.max(0, Math.min(1, value)))
          }
        />
      </box>
      <Row label="Default" value={inputName} valueMaxWidthChars={32} />
      <For each={microphones((list) => (list ?? []).filter(isMicrophone))}>
        {(device: Wp.Endpoint) => <DeviceChoice device={device} />}
      </For>
    </box>
  )
}
