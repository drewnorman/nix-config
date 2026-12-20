import type { Accessor } from "ags"

export type AudioDevice = {
  name: string
  description: string
  active: boolean
}

export type WifiNetwork = {
  ssid: string
  locked: boolean
  connected: boolean
}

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
  name: string
  active?: boolean
  visible?: boolean
  focused?: boolean
  current_workspace?: boolean
  non_empty?: boolean
  urgent?: boolean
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
  | "network"
  | "tailscale"
  | "bluetooth"
  | "audio"
  | "display"
  | "performance"
  | "session"
  | "power"

export type PopupProps = {
  popup: Accessor<PopupName>
  setPopup: (popup: PopupName) => void
}
