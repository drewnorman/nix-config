import { createComputed, type Accessor } from "ags"
import type { PopupName } from "../types"

export function ToolButton({
  name,
  className,
  label,
  tooltipText,
  visible = true,
  popup,
  setPopup,
}: {
  name: PopupName
  className?: string | Accessor<string>
  label: string | Accessor<string>
  tooltipText?: string | Accessor<string>
  visible?: boolean | Accessor<boolean>
  popup: Accessor<PopupName>
  setPopup: (popup: PopupName) => void
}) {
  return (
    <button
      visible={visible}
      tooltipText={tooltipText}
      class={createComputed(() => {
        const style = typeof className === "function" ? className() : className
        return ["tool", style, popup() === name ? "active" : ""].filter(Boolean).join(" ")
      })}
      onClicked={() => setPopup(popup() === name ? "" : name)}
    >
      <label label={label} />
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
