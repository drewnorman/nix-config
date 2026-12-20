import type { PopupProps } from "../types"
import { ToolButton, Row } from "../components/Controls"
import { tailscaleStatus, refreshTailscaleStatus } from "../services/status"
import { run } from "../lib/commands"
import Gtk from "gi://Gtk?version=4.0"

const tailscaleStateLabel = (state?: string) => {
  switch (state) {
    case "Running":
      return "Active"
    case "Stopped":
      return "Inactive"
    case "NeedsLogin":
      return "Needs login"
    case "Starting":
      return "Starting"
    case "NoState":
      return "Not configured"
    default:
      return "Unavailable"
  }
}

export function TailscaleButton({ popup, setPopup }: PopupProps) {
  const label = tailscaleStatus((value) => (value.BackendState === "Running" ? "󰌷" : "󰌸"))
  const tooltip = tailscaleStatus(
    (value) => `Tailscale ${value.BackendState === "Running" ? "active" : "inactive"}`,
  )

  return (
    <ToolButton
      name="tailscale"
      className="tailscale"
      label={label}
      tooltipText={tooltip}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function TailscaleContent() {
  void refreshTailscaleStatus()

  const stateLabel = tailscaleStatus((value) => tailscaleStateLabel(value.BackendState))
  const device = tailscaleStatus((value) =>
    (value.Self?.DNSName || value.Self?.HostName || "Unavailable").replace(/\.$/, ""),
  )
  const tailnet = tailscaleStatus((value) => value.CurrentTailnet?.Name ?? "Unavailable")
  const ipv4 = tailscaleStatus((value) => value.TailscaleIPs?.find((ip) => !ip.includes(":")) ?? "None")
  const ipv6 = tailscaleStatus((value) => value.TailscaleIPs?.find((ip) => ip.includes(":")) ?? "None")
  const exitNode = tailscaleStatus((value) =>
    value.ExitNodeStatus
      ? `${value.ExitNodeStatus.Online ? "Online" : "Offline"}${value.ExitNodeStatus.TailscaleIPs?.[0] ? ` (${value.ExitNodeStatus.TailscaleIPs[0]})` : ""}`
      : "Not in use",
  )
  const active = tailscaleStatus((value) => value.BackendState === "Running")
  const toggle = () => {
    const command =
      tailscaleStatus().BackendState === "Running"
        ? ["tailscale", "down"]
        : ["tailscale", "up", "--timeout=10s", "--accept-routes"]

    void run(command).then(refreshTailscaleStatus)
  }

  return (
    <box orientation={Gtk.Orientation.VERTICAL} spacing={8}>
      <Row label="Status" value={stateLabel} />
      <Row label="Device" value={device} valueMaxWidthChars={36} />
      <Row label="Tailnet" value={tailnet} valueMaxWidthChars={36} />
      <Row label="IPv4" value={ipv4} />
      <Row label="IPv6" value={ipv6} valueMaxWidthChars={36} />
      <Row label="Exit node" value={exitNode} valueMaxWidthChars={36} />
      <button class={active((value) => (value ? "choice active" : "choice"))} onClicked={toggle}>
        <label label={active((value) => (value ? "Disconnect" : "Connect"))} />
      </button>
    </box>
  )
}
