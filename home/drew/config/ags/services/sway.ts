import { createState } from "ags"
import { execAsync, subprocess } from "ags/process"
import GLib from "gi://GLib"
import { displays } from "../display-layout"
import { anyPopupOpen, closeAllPopups } from "../components/Popups"
import { parseArray } from "../lib/commands"
import type { WorkspaceSlot, SwayWorkspace, SwayOutput, SwayState } from "../types"

export const [swayState, setSwayState] = createState<SwayState>({ outputs: [], workspaces: [] })
let swayEvents: ReturnType<typeof subprocess> | null = null
let swayRefreshPending = false
let swayRefreshQueued = false
let swayOutputsDirty = true
let swayRefreshTimer: GLib.Source | null = null
let lastSwayState = ""

const workspaceOwners = displays
  .flatMap(({ name, workspaces }) => workspaces.map((num) => ({ num, output: name })))
  .sort((a, b) => a.num - b.num)

export const workspacesForConnector = ({ outputs, workspaces }: SwayState, connector: string) => {
  const activeOutputs = outputs
    .filter((output) => output.active)
    .map((output) => output.name)
    .filter(Boolean)
  const firstActiveOutput = activeOutputs[0] ?? connector

  return workspaceOwners.flatMap(({ num, output }): Array<WorkspaceSlot> => {
    const slotOutputActive = activeOutputs.includes(output)
    if (output !== connector && (slotOutputActive || connector !== firstActiveOutput)) return []

    const workspace = workspaces.find(
      (item) => item.num === num && (item.output === connector || item.output === output),
    )
    const active = Boolean(workspace?.visible)
    const nonEmpty = Boolean(workspace && (workspace.representation ?? "") !== "")
    if (!active && !nonEmpty) return []

    return [
      {
        num,
        name: workspace?.name ?? `${num}`,
        active,
        visible: workspace?.visible ?? false,
        focused: workspace?.focused ?? false,
        urgent: workspace?.urgent ?? false,
        current_workspace: active,
        non_empty: nonEmpty,
      },
    ]
  })
}

const refreshSwayState = async () => {
  if (swayRefreshPending) {
    swayRefreshQueued = true
    return
  }
  swayRefreshPending = true
  const queryOutputs = swayOutputsDirty
  swayOutputsDirty = false

  try {
    const [outputs, workspacesRaw] = await Promise.all([
      queryOutputs
        ? execAsync(["swaymsg", "-r", "-t", "get_outputs"]).then(parseArray<SwayOutput>)
        : swayState().outputs,
      execAsync(["swaymsg", "-r", "-t", "get_workspaces"]),
    ])
    const next = {
      outputs,
      workspaces: parseArray<SwayWorkspace>(workspacesRaw),
    }
    const nextJson = JSON.stringify(next)

    if (nextJson !== lastSwayState) {
      lastSwayState = nextJson
      setSwayState(next)
    }
  } catch (error) {
    swayOutputsDirty ||= queryOutputs
    console.error("Failed to refresh sway state", error)
  } finally {
    swayRefreshPending = false
    if (swayRefreshQueued) {
      swayRefreshQueued = false
      void refreshSwayState()
    }
  }
}

const scheduleSwayRefresh = (outputsChanged: boolean) => {
  swayOutputsDirty ||= outputsChanged
  if (swayRefreshTimer) return
  swayRefreshTimer = setTimeout(() => {
    swayRefreshTimer = null
    void refreshSwayState()
  }, 40)
}

export const ensureSwayState = () => {
  if (swayEvents) return

  void refreshSwayState()
  swayEvents = subprocess(
    ["swaymsg", "-r", "-m", "-t", "subscribe", '["workspace","window","output"]'],
    (raw) => {
      try {
        const event = JSON.parse(raw)
        if (!event.change) return
        const outputChanged = event.change === "unspecified"
        const workspaceChanged = "current" in event
        const windowChanged = "container" in event
        const workspaceContentsChanged =
          windowChanged && ["new", "close", "move", "urgent", "floating"].includes(event.change)
        if ((windowChanged || workspaceChanged) && anyPopupOpen()) closeAllPopups()
        if (outputChanged || workspaceChanged || workspaceContentsChanged) {
          scheduleSwayRefresh(outputChanged)
        }
      } catch (error) {
        console.error("Failed to read sway event", error)
      }
    },
    (error) => {
      console.error("Sway event subscription failed", error)
      swayEvents = null
    },
  )
}
