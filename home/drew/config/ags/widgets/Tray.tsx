import { type Accessor, For, createBinding, onCleanup } from "ags"
import AstalTray from "gi://AstalTray"
import Gtk from "gi://Gtk?version=4.0"
import { closeAllPopups } from "../components/Popups"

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
      closeAllPopups()
      if (!showMenu()) {
        item.secondary_activate(0, 0)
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
        closeAllPopups()
        if (!item.isMenu || !showMenu()) {
          item.activate(0, 0)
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

export function Tray() {
  const tray = AstalTray.get_default()
  const items = createBinding(tray, "items")

  return (
    <box class="tray" spacing={0}>
      <For each={items} id={(item) => item.itemId}>
        {(item) => <TrayItem item={item} />}
      </For>
    </box>
  )
}
