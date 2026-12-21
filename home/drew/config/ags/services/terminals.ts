import GLib from "gi://GLib"
import { execAsync } from "ags/process"
import { command } from "../lib/commands"
import { terminalModes } from "../lib/terminals"
import { tiledOpacity } from "../terminal-theme"

export function terminalOpacity() {
  const display = GLib.getenv("WAYLAND_DISPLAY")
  const runtime = GLib.get_user_runtime_dir()
  const applied = new Map<number, boolean>()
  let startup = true

  return async (tree: unknown) => {
    if (!display) return
    const modes = terminalModes(tree)
    for (const pid of applied.keys()) if (!modes.has(pid)) applied.delete(pid)
    // Reconcile existing terminals on AGS/theme startup: IPC overrides survive
    // a config reload. Newly launched tiled terminals already use the theme.
    const reconcile = startup
    startup = false
    await Promise.all(
      Array.from(modes, async ([pid, opaque]) => {
        if (applied.get(pid) === opaque || (!reconcile && !opaque && !applied.has(pid))) return
        const socket = `${runtime}/Alacritty-${display}-${pid}.sock`
        if (!GLib.file_test(socket, GLib.FileTest.EXISTS)) return
        try {
          // Set only opacity. A config reset would also discard unrelated overrides.
          await execAsync([
            ...command("alacritty"),
            "msg",
            "--socket",
            socket,
            "config",
            "--window-id",
            "-1",
            `window.opacity=${opaque ? "1.0" : tiledOpacity}`,
          ])
          applied.set(pid, opaque)
        } catch {
          // A closing terminal can remove its socket during the tree query.
          if (GLib.file_test(socket, GLib.FileTest.EXISTS)) console.warn("Could not set terminal opacity")
        }
      }),
    )
  }
}
