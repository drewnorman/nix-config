import { createState, onCleanup } from "ags"
import { execAsync, subprocess } from "ags/process"
import { displays } from "../display-layout"
import { anyPopupOpen, closeAllPopups } from "../components/Popups"
import { parseJson, record } from "../lib/status"
import { swayEvent, workspaceSlots } from "../lib/workspaces"
import type { SwayState } from "../types"

const owners = displays
  .flatMap(({ name, workspaces }) => workspaces.map((num) => ({ num, output: name })))
  .sort((a, b) => a.num - b.num)
const [state, setState] = createState<SwayState>({ outputs: [], workspaces: [] })
export const slotsFor = (connector: string) => state((s) => workspaceSlots(s, owners, connector))

async function query(kind: "get_outputs" | "get_workspaces") {
  const result = parseJson(await execAsync(["swaymsg", "-r", "-t", kind]))
  if (!Array.isArray(result) || !result.every(record)) throw new Error(`Invalid Sway ${kind} response`)
  return result
}

export function startSway() {
  let events: ReturnType<typeof subprocess> | undefined
  let refreshTimer: ReturnType<typeof setTimeout> | undefined
  let retryTimer: ReturnType<typeof setTimeout> | undefined
  let stopped = false,
    pending = false,
    queued = false,
    outputsDirty = true
  let delay = 250
  let previous = ""

  async function refresh() {
    refreshTimer = undefined
    if (stopped) return
    if (pending) {
      queued = true
      return
    }
    pending = true
    const outputsChanged = outputsDirty
    outputsDirty = false
    try {
      const [outputs, workspaces] = await Promise.all([
        outputsChanged ? query("get_outputs") : state().outputs,
        query("get_workspaces"),
      ])
      if (stopped) return
      const next = { outputs, workspaces }
      const key = JSON.stringify(next)
      if (previous !== key) {
        previous = key
        setState(next)
      }
      delay = 250
    } catch (error) {
      outputsDirty ||= outputsChanged
      if (!stopped) {
        console.error("Sway state unavailable", error)
        schedule(2000)
      }
    } finally {
      pending = false
      if (queued) {
        queued = false
        schedule(40)
      }
    }
  }
  function schedule(ms: number) {
    if (!stopped && !refreshTimer) refreshTimer = setTimeout(() => void refresh(), ms)
  }
  function retry() {
    events = undefined
    if (stopped || retryTimer) return
    retryTimer = setTimeout(subscribe, delay)
    delay = Math.min(delay * 2, 10000)
  }
  function subscribe() {
    retryTimer = undefined
    if (stopped || events) return
    try {
      events = subprocess(
        ["swaymsg", "-r", "-m", "-t", "subscribe", '["workspace","window","output"]'],
        (raw) => {
          const event = swayEvent(raw)
          if (!event) return
          if (event.close && anyPopupOpen()) closeAllPopups()
          if (event.refresh) {
            outputsDirty ||= event.output
            schedule(40)
          }
        },
        (error) => console.error("Sway event subscription", error),
      )
      events.connect("exit", retry)
      outputsDirty = true
      schedule(0)
    } catch (error) {
      console.error("Sway subscription unavailable", error)
      retry()
    }
  }
  subscribe()
  onCleanup(() => {
    stopped = true
    if (refreshTimer) clearTimeout(refreshTimer)
    if (retryTimer) clearTimeout(retryTimer)
    events?.kill()
  })
}
