import { record } from "./status"

// Sway's container ID is not Alacritty's window ID. Only address a process
// socket when it owns exactly one window, including hidden scratchpad windows.
export function terminalModes(tree: unknown) {
  const modes = new Map<number, boolean>()
  const seen = new Set<number>()
  function visit(node: unknown, opaque = false) {
    if (!record(node)) return
    opaque ||= node.type === "floating_con" || (node.type === "con" && !!node.fullscreen_mode)
    const pid = node.pid
    if (typeof pid === "number" && Number.isSafeInteger(pid) && pid > 0) {
      if (seen.has(pid)) modes.delete(pid)
      else if (node.app_id === "Alacritty") modes.set(pid, opaque)
      seen.add(pid)
    }
    if (Array.isArray(node.nodes)) for (const child of node.nodes) visit(child, opaque)
    if (Array.isArray(node.floating_nodes)) for (const child of node.floating_nodes) visit(child, true)
  }
  visit(tree)
  return modes
}
