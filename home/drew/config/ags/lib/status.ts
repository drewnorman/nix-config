import type { StatusJson, TailscaleStatus } from "../types"

export function parseJson(raw: string): unknown {
  try {
    return JSON.parse(raw)
  } catch {
    return null
  }
}

export const record = (v: unknown): v is Record<string, unknown> =>
  !!v && typeof v === "object" && !Array.isArray(v)
const str = (v: unknown) => (typeof v === "string" ? v : undefined)
const strings = (v: unknown) =>
  Array.isArray(v) ? v.filter((s): s is string => typeof s === "string") : undefined

export function parseArray<T>(raw: string): T[] {
  const v = parseJson(raw)
  return Array.isArray(v) ? (v.filter((item) => record(item)) as T[]) : []
}

export function parseStatus(raw: string): StatusJson {
  const v = parseJson(raw)
  if (!record(v) || typeof v.running !== "boolean") return {}
  return {
    running: v.running,
    period: str(v.period) ?? "Unknown",
    temperature: str(v.temperature) ?? "Unknown",
    brightness: str(v.brightness) ?? "Unknown",
  }
}

export function parseTailscaleStatus(raw: string): TailscaleStatus {
  const v = parseJson(raw)
  if (!record(v)) return { BackendState: "Unavailable" }
  const self = v.Self,
    net = v.CurrentTailnet,
    exit = v.ExitNodeStatus
  return {
    BackendState: str(v.BackendState) ?? "Unavailable",
    TailscaleIPs: strings(v.TailscaleIPs),
    Self: record(self) ? { HostName: str(self.HostName), DNSName: str(self.DNSName) } : undefined,
    CurrentTailnet: record(net) ? { Name: str(net.Name) } : undefined,
    ExitNodeStatus: record(exit)
      ? { Online: exit.Online === true, TailscaleIPs: strings(exit.TailscaleIPs) }
      : undefined,
  }
}
