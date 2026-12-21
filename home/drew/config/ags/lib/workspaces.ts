import type { SwayState, WorkspaceSlot } from "../types"
import { record, parseJson } from "./status"

export function workspaceSlots(
  { outputs, workspaces }: SwayState,
  owners: { num: number; output: string }[],
  connector: string,
): WorkspaceSlot[] {
  const active = outputs.filter((o) => o.active).map((o) => o.name)
  return owners.flatMap(({ num, output }) => {
    const w = workspaces.find((item) => item.num === num)
    if (!w) return []
    const owner =
      w.output && active.includes(w.output) ? w.output : active.includes(output) ? output : active[0]
    if (owner !== connector) return []
    const nonEmpty = !!w.representation
    if (!w.visible && !nonEmpty && !w.urgent) return []
    return [{ num, visible: !!w.visible, focused: !!w.focused, urgent: !!w.urgent, nonEmpty }]
  })
}

// For reuses the child for an unchanged key, including its original CSS classes.
export const workspaceKey = (w: WorkspaceSlot) =>
  [w.num, w.visible, w.focused, w.urgent, w.nonEmpty].join(":")

export function swayEvent(raw: string) {
  const e = parseJson(raw)
  if (!record(e) || typeof e.change !== "string") return
  const output = e.change === "unspecified"
  const workspace = "current" in e
  const window = "container" in e
  const terminals =
    record(e.container) &&
    (e.container.app_id === "Alacritty" || !e.container.app_id) &&
    ["new", "close", "move", "floating", "fullscreen_mode"].includes(e.change)
  return {
    output,
    terminals,
    close: window || workspace,
    refresh:
      output || workspace || (window && ["new", "close", "move", "urgent", "floating"].includes(e.change)),
  }
}
