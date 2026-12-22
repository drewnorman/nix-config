import { workspaceKey } from "../lib/workspaces"
import { For } from "ags"
import { slotsFor } from "../services/sway"
import type { WorkspaceSlot } from "../types"
import { run } from "../lib/commands"

export function Workspaces({ connector }: { connector: string }) {
  return (
    <box class="workspaces" spacing={2}>
      <For each={slotsFor(connector)} id={workspaceKey}>
        {(workspace: WorkspaceSlot) => {
          const className = [
            "workspace",
            workspace.visible ? "visible" : "",
            workspace.focused ? "focused" : "",
            workspace.nonEmpty ? "non-empty" : "",
            workspace.urgent ? "urgent" : "",
          ]
            .filter(Boolean)
            .join(" ")

          return (
            <button
              class={className}
              tooltipText={`Workspace ${workspace.num} · ${workspace.urgent ? "Needs attention" : workspace.focused ? "Focused" : workspace.visible ? "Visible" : "Occupied"}`}
              onClicked={() => run(["swaymsg", "workspace", "number", String(workspace.num)])}
            >
              <label label={`${workspace.num}`} />
            </button>
          )
        }}
      </For>
    </box>
  )
}
