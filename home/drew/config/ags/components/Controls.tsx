import { createComputed, type Accessor } from "ags"
import type Gtk from "gi://Gtk?version=4.0"
import type { PopupName, PopupProps } from "../types"

export function ToolButton({
  name,
  className,
  label,
  children,
  tooltipText,
  visible = true,
  popup,
  setPopup,
}: PopupProps & {
  name: PopupName
  className?: string | Accessor<string>
  tooltipText: string | Accessor<string>
  visible?: boolean | Accessor<boolean>
} & ({ label: string | Accessor<string>; children?: never } | { children: JSX.Element; label?: never })) {
  return (
    <button
      visible={visible}
      tooltipText={tooltipText}
      class={createComputed(() => {
        const style = typeof className === "function" ? className() : className
        return ["tool", style, popup() === name ? "active" : ""].filter(Boolean).join(" ")
      })}
      onClicked={(button: Gtk.Button) => setPopup(popup() === name ? "" : name, button)}
    >
      {children ?? <label label={label} />}
    </button>
  )
}

export function Row({
  label,
  value,
  valueMaxWidthChars = 80,
}: {
  label: string
  value: string | Accessor<string>
  valueMaxWidthChars?: number
}) {
  return (
    <box class="row" spacing={10}>
      <label class="row-label" xalign={0} label={label} />
      <label
        class="row-value"
        xalign={1}
        hexpand
        ellipsize={3}
        maxWidthChars={valueMaxWidthChars}
        label={value}
      />
    </box>
  )
}
