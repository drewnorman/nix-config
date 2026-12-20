import { createState, onCleanup } from "ags"
import { execAsync, subprocess } from "ags/process"
import { parseTailscaleStatus } from "../lib/commands"
import type { TailscaleStatus } from "../types"

export const [tailscaleStatus, setTailscaleStatus] = createState<TailscaleStatus>({
  BackendState: "Unavailable",
})
export const [networkIcon, setNetworkIcon] = createState("󰤭")
let tailscaleRequest = 0
export const refreshTailscaleStatus = async () => {
  const request = ++tailscaleRequest
  const raw = await execAsync(["tailscale", "status", "--json", "--peers=false"]).catch(() => "")
  if (request === tailscaleRequest) setTailscaleStatus(parseTailscaleStatus(raw))
}

const refreshNetworkIcon = async () => {
  const addresses = await execAsync(["ip", "-brief", "addr", "show", "scope", "global"]).catch(() => "")
  const wired = /^(en|eth)/m.test(addresses)
  setNetworkIcon(wired ? "󰈀" : addresses ? "󰤨" : "󰤭")
}

export function startBarStatus() {
  void refreshTailscaleStatus()
  const tailscaleTimer = setInterval(refreshTailscaleStatus, 15000)
  let networkRefresh: ReturnType<typeof setTimeout> | null = null
  let networkRestart: ReturnType<typeof setTimeout> | null = null
  let networkMonitor: ReturnType<typeof subprocess> | null = null
  let networkExit = 0

  const startNetworkMonitor = () => {
    networkRestart = null
    networkMonitor = subprocess(["ip", "monitor", "link", "address"], () => {
      if (networkRefresh) return
      networkRefresh = setTimeout(() => {
        networkRefresh = null
        void refreshNetworkIcon()
      }, 100)
    })
    networkExit = networkMonitor.connect("exit", () => {
      networkMonitor = null
      networkRestart = setTimeout(startNetworkMonitor, 5000)
    })
    void refreshNetworkIcon()
  }
  startNetworkMonitor()

  onCleanup(() => {
    clearInterval(tailscaleTimer)
    if (networkRefresh) clearTimeout(networkRefresh)
    if (networkRestart) clearTimeout(networkRestart)
    if (networkMonitor) {
      networkMonitor.disconnect(networkExit)
      networkMonitor.kill()
    }
  })
}
