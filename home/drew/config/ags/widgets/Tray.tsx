import { type Accessor, For, createBinding, onCleanup } from "ags"
import AstalTray from "gi://AstalTray"
import Gtk from "gi://Gtk?version=4.0"
import { ToolButton } from "../components/Controls"
import { closeAllPopups } from "../components/Popups"
import type { PopupProps } from "../types"

// Register as a tray host even when no monitor has the popup open.
const items = createBinding(AstalTray.get_default(), "items")
const hasItems = items((list) => list.length > 0)

function TrayItem({ item }: { item: AstalTray.TrayItem }) {
  let button: Gtk.Button | null = null
  let popover: Gtk.PopoverMenu | null = null
  let actionGroupSignal = 0
  let menuModelSignal = 0
  let closedSignal = 0

  const disposeMenu = () => {
    const oldPopover = popover
    popover = null
    if (actionGroupSignal) item.disconnect(actionGroupSignal)
    if (menuModelSignal) item.disconnect(menuModelSignal)
    if (oldPopover && closedSignal) oldPopover.disconnect(closedSignal)
    actionGroupSignal = 0
    menuModelSignal = 0
    closedSignal = 0
    oldPopover?.popdown()
    oldPopover?.unparent()
  }

  const showMenu = () => {
    if (!button) return false
    disposeMenu()
    item.about_to_show()
    const model = item.menuModel
    if (!model) return false

    const menu = Gtk.PopoverMenu.new_from_model(model)
    popover = menu
    menu.set_parent(button)
    menu.insert_action_group("dbusmenu", item.actionGroup)
    closedSignal = menu.connect("closed", () => {
      if (popover === menu) disposeMenu()
    })

    actionGroupSignal = item.connect("notify::action-group", () => {
      menu.insert_action_group("dbusmenu", item.actionGroup)
    })
    menuModelSignal = item.connect("notify::menu-model", () => {
      menu.set_menu_model(item.menuModel)
    })
    menu.popup()
    return true
  }

  const init = (self: Gtk.Button) => {
    button = self
    const secondaryClick = Gtk.GestureClick.new()
    secondaryClick.set_button(3)
    secondaryClick.connect("pressed", () => {
      if (!showMenu()) {
        item.secondary_activate(0, 0)
        closeAllPopups()
      }
    })
    self.add_controller(secondaryClick)
  }

  onCleanup(() => {
    disposeMenu()
    button = null
  })

  return (
    <button
      $={init}
      class="tray-item"
      tooltipText={createBinding(item, "tooltipText")((tooltip) => tooltip || item.title || "Tray item")}
      onClicked={() => {
        // Keep the parent panel mounted while a menu is anchored to this button.
        if (!item.isMenu || !showMenu()) {
          item.activate(0, 0)
          closeAllPopups()
        }
      }}
    >
      <image
        gicon={createBinding(item, "gicon") as Accessor<NonNullable<typeof item.gicon>>}
        pixelSize={16}
      />
    </button>
  )
}

export function TrayButton({ popup, setPopup }: PopupProps) {
  return (
    <ToolButton
      name="tray"
      className="tray"
      label="󱊖"
      tooltipText={items((list) => `System tray · ${list.length} ${list.length === 1 ? "item" : "items"}`)}
      visible={hasItems}
      popup={popup}
      setPopup={setPopup}
    />
  )
}

export function TrayContent() {
  onCleanup(
    items.subscribe(() => {
      if (!items().length) closeAllPopups()
    }),
  )
  return (
    <Gtk.ScrolledWindow
      class="tray-scroll"
      propagateNaturalHeight
      maxContentHeight={300}
      hscrollbarPolicy={Gtk.PolicyType.NEVER}
    >
      <Gtk.FlowBox
        class="tray-grid"
        halign={Gtk.Align.START}
        selectionMode={Gtk.SelectionMode.NONE}
        maxChildrenPerLine={5}
        columnSpacing={4}
        rowSpacing={4}
      >
        <For each={items} id={(item) => item.itemId}>
          {(item) => (
            <Gtk.FlowBoxChild>
              <TrayItem item={item} />
            </Gtk.FlowBoxChild>
          )}
        </For>
      </Gtk.FlowBox>
    </Gtk.ScrolledWindow>
  )
}
