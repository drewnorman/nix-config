// Replace only the tray provider in the disposable AGS copy. The real popup,
// item bindings, Gtk.PopoverMenu and cleanup still run.
import Gio from "gi://Gio"
import GObject from "gi://GObject"
import Gtk from "gi://Gtk?version=4.0"

const Tray = GObject.registerClass(
  { Properties: { items: GObject.ParamSpec.jsobject("items", "", "", GObject.ParamFlags.READWRITE) } },
  class Tray extends GObject.Object {},
)
const tray = new Tray({ items: [] })
export default { get_default: () => tray }

let activations = 0
function item(title, isMenu) {
  const menuModel = new Gio.Menu()
  menuModel.append("Open", "dbusmenu.open")
  const actionGroup = new Gio.SimpleActionGroup()
  actionGroup.add_action(Gio.SimpleAction.new("open", null))
  return Object.assign(new GObject.Object(), {
    itemId: title,
    tooltipText: title,
    gicon: Gio.ThemedIcon.new("preferences-system-symbolic"),
    isMenu,
    menuModel,
    actionGroup,
    about_to_show() {},
    activate() {
      activations++
    },
  })
}

export function trayRequest(cmd, windows, children) {
  const panel = windows.find((w) => w.name === "bar-popup-HEADLESS-1-tray")
  const contents = children(panel)
  const buttons = contents.filter((w) => w.has_css_class("tray-item"))
  switch (cmd) {
    case "bars":
      return String(
        windows
          .filter((w) => w.name.startsWith("bar-HEADLESS-"))
          .flatMap(children)
          .filter((w) => w.has_css_class("tray") && w.get_mapped()).length,
      )
    case "add":
      tray.items = [item("Launch", false), item("Menu", true)]
      break
    case "drop":
      tray.items = tray.items.slice(0, 1)
      break
    case "clear":
      tray.items = []
      break
    case "items":
      return buttons
        .filter((w) => w.get_mapped())
        .map((w) => w.get_tooltip_text())
        .join(",")
    case "menu":
      return contents.some((w) => w instanceof Gtk.PopoverMenu && w.get_visible()) ? "open" : "closed"
    case "Launch":
    case "Menu":
      buttons.find((w) => w.get_tooltip_text() === cmd).emit("clicked")
      break
    case "activations":
      return String(activations)
    default:
      return "unknown"
  }
  return "ok"
}
