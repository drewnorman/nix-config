import { createState, onCleanup } from "ags"
import { execAsync } from "ags/process"
import { parseTailscaleStatus } from "../lib/status"
import type { TailscaleStatus } from "../types"

export const [tailscaleStatus, setTailscaleStatus] = createState<TailscaleStatus>({
  BackendState: "Unavailable",
})

let tailscaleRequest = 0
export const refreshTailscaleStatus = async () => {
  const request = ++tailscaleRequest
  const raw = await execAsync(["tailscale", "status", "--json", "--peers=false"]).catch(() => "")
  if (request === tailscaleRequest) setTailscaleStatus(parseTailscaleStatus(raw))
}

export function startBarStatus() {
  void refreshTailscaleStatus()
  const timer = setInterval(refreshTailscaleStatus, 15000)
  onCleanup(() => {
    clearInterval(timer)
    tailscaleRequest++
  })
}
