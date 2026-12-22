import type { Accessor } from "ags"
import type Gtk from "gi://Gtk?version=4.0"

export type StatusJson = {
  running?: boolean
  period?: string
  temperature?: string
  brightness?: string
}

export type TailscaleStatus = {
  BackendState?: string
  TailscaleIPs?: Array<string>
  Self?: {
    HostName?: string
    DNSName?: string
  }
  CurrentTailnet?: {
    Name?: string
  }
  ExitNodeStatus?: {
    Online?: boolean
    TailscaleIPs?: Array<string>
  }
}

export type WorkspaceSlot = {
  num: number
  focused: boolean
  visible: boolean
  nonEmpty: boolean
  urgent: boolean
}

export type SwayOutput = {
  name?: string
  active?: boolean
}

export type SwayWorkspace = {
  num?: number
  name?: string
  output?: string
  visible?: boolean
  focused?: boolean
  urgent?: boolean
  representation?: string
}

export type SwayState = {
  outputs: Array<SwayOutput>
  workspaces: Array<SwayWorkspace>
}

export type PopupName =
  | ""
  | "clock"
  | "tray"
  | "network"
  | "tailscale"
  | "bluetooth"
  | "speaker"
  | "microphone"
  | "display"
  | "performance"
  | "notifications"
  | "clipboard"
  | "presentation"
  | "session"
  | "power"

export type PopupProps = {
  popup: Accessor<PopupName>
  setPopup: (popup: PopupName, button?: Gtk.Button) => void
}
