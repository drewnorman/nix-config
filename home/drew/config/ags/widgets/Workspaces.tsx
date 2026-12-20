import { For } from "ags"
import { ensureSwayState, swayState, workspacesForConnector } from "../services/sway"
import type { WorkspaceSlot } from "../types"
import { run } from "../lib/commands"

export function Workspaces({ connector }: { connector: string }) {
  ensureSwayState()

  return (
    <box class="workspaces" spacing={2}>
      <For
        each={swayState((state) => workspacesForConnector(state, connector))}
        id={(workspace: WorkspaceSlot) =>
          `${workspace.num}-${workspace.focused ? "focused" : "unfocused"}-${workspace.non_empty ? "non-empty" : "empty"}`
        }
      >
        {(workspace: WorkspaceSlot) => {
          const className = [
            "workspace",
            workspace.focused ? "focused" : "",
            workspace.non_empty ? "non-empty" : "",
            workspace.urgent ? "urgent" : "",
          ]
            .filter(Boolean)
            .join(" ")

          return (
            <button
              class={className}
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
