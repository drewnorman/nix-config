import { record, parseJson } from "./status"

export function linkStatus(raw: string) {
  const v = parseJson(raw)
  if (!record(v) || !Array.isArray(v.Interfaces)) throw Error("Invalid networkd response")
  const active = v.Interfaces.filter(record).filter(
    (link) =>
      !link.Kind && link.OperationalState === "routable" && (link.Type === "ether" || link.Type === "wlan"),
  )
  const wired = active.some((link) => link.Type === "ether")
  const medium = wired ? "Ethernet" : active.length ? "Wi-Fi" : "Disconnected"
  const icon = wired ? "󰈀" : active.length ? "󰤨" : "󰤭"
  const status = active
    .map((link) => {
      const addresses = Array.isArray(link.Addresses)
        ? link.Addresses.filter(record)
            .filter((a) => a.Scope === 0)
            .map((a) => a.AddressString)
            .filter(Boolean)
        : []
      return [link.Name, ...addresses].join(" ")
    })
    .join("\n")
  return { icon, medium, status: status || "Disconnected" }
}

const station = "net.connman.iwd.Station"
function iface(object: unknown, key: string) {
  if (!record(object)) return
  const props = object[key]
  return record(props) ? props : undefined
}
export function activeStation(objects: Record<string, unknown>) {
  const stations = Object.keys(objects).filter((path) => iface(objects[path], station))
  return stations.find((path) => iface(objects[path], station)?.ConnectedNetwork) ?? stations[0]
}
export function wifiStatus(objects: Record<string, unknown>, path: string, ordered: unknown) {
  if (!Array.isArray(ordered)) throw Error("Invalid iwd response")
  const props = iface(objects[path], station)
  const rows = ordered.flatMap((pair) => {
    if (!Array.isArray(pair) || typeof pair[0] !== "string") return []
    const net = iface(objects[pair[0]], "net.connman.iwd.Network")
    if (!net || typeof net.Name !== "string" || !net.Name) return []
    // GetOrderedNetworks reports hundredths of a dBm.
    const signal =
      Number.isFinite(pair[1]) && pair[1] < 0 ? `${Math.round(pair[1] / 100)} dBm` : "Unavailable"
    return [
      {
        ssid: net.Name,
        signal,
        connected: net.Connected === true || props?.ConnectedNetwork === pair[0],
        locked: net.Type !== "open",
      },
    ]
  })
  const current = rows.find((n) => n.connected)
  return {
    path,
    scanning: props?.Scanning === true,
    ssid: current?.ssid ?? "Disconnected",
    signal: current?.signal ?? "Unavailable",
    networks: rows.slice(0, 8),
  }
}
