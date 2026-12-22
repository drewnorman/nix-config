// Imported only into the temporary test copy of the application.
import { trayRequest } from "./tray"
import app from "ags/gtk4/app"
import Gio from "gi://Gio"
import GLib from "gi://GLib"
import Gtk from "gi://Gtk?version=4.0"

let online = true
let awake = false
let recording = false
let presentation = "inactive"
const historyUnit = "drew-clipboard.service"
const presentationUnit = "drew-presentation.service"
const gammastepUnit = "gammastep.service"
const bus = Gio.DBus.session
const network = "org.freedesktop.network1"
const systemd = "org.freedesktop.systemd1"
const unit = "drew-ags-keep-awake.service"
const services = []
function serve(name, path, methods, implementation, iface = name + ".Manager") {
  const api = Gio.DBusExportedObject.wrapJSObject(
    `<node><interface name="${iface}">${methods}</interface></node>`,
    implementation,
  )
  api.export(bus, path)
  services.push(api)
  Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE, null, null)
}
serve(
  network,
  "/org/freedesktop/network1",
  '<method name="Describe"><arg type="s" direction="out"/></method>',
  {
    Describe() {
      return JSON.stringify({
        Interfaces: online ? [{ Name: "fixture0", Type: "ether", OperationalState: "routable" }] : [],
      })
    },
  },
)
serve(
  systemd,
  "/org/freedesktop/systemd1",
  `<method name="Subscribe"/><method name="Unsubscribe"/>
<method name="ListUnitsByPatterns"><arg type="as" direction="in"/><arg type="as" direction="in"/><arg type="a(ssssssouso)" direction="out"/></method>`,
  {
    Subscribe() {},
    Unsubscribe() {},
    ListUnitsByPatterns(states, patterns) {
      const units = {
        [unit]: awake ? "active" : "inactive",
        [historyUnit]: recording ? "active" : "inactive",
        [presentationUnit]: presentation,
        [gammastepUnit]: presentation === "active" ? "inactive" : "active",
      }
      return Object.entries(units)
        .filter(([id, state]) => patterns.includes(id) && (!states.length || states.includes(state)))
        .map(([id, state]) => [
          id,
          "test",
          "loaded",
          state,
          state === "active" ? "running" : "dead",
          "",
          "/",
          0,
          "",
          "/",
        ])
    },
  },
)
const iwd = "net.connman.iwd"
let scans = 0
serve(
  iwd,
  "/",
  '<method name="GetManagedObjects"><arg type="a{oa{sa{sv}}}" direction="out"/></method>',
  {
    GetManagedObjects() {
      return {
        "/station": {
          [iwd + ".Station"]: online ? { ConnectedNetwork: new GLib.Variant("o", "/wifi") } : {},
        },
        "/wifi": {
          [iwd + ".Network"]: {
            Name: new GLib.Variant("s", "Fixture Wi-Fi"),
            Type: new GLib.Variant("s", "psk"),
          },
        },
      }
    },
  },
  "org.freedesktop.DBus.ObjectManager",
)
serve(
  iwd,
  "/station",
  '<method name="GetOrderedNetworks"><arg type="a(on)" direction="out"/></method><method name="Scan"/>',
  {
    GetOrderedNetworks() {
      return online ? [["/wifi", -5430]] : []
    },
    Scan() {
      scans++
    },
  },
  iwd + ".Station",
)
function children(w) {
  const result = [w]
  for (let c = w.get_first_child(); c; c = c.get_next_sibling()) result.push(...children(c))
  return result
}
export function requestHandler([cmd, name, value, widthRequest], reply) {
  const windows = app.get_windows()
  const output = ["open", "alignment", "widen"].includes(cmd) && value ? value : "1"
  const bar = windows.find((w) => w.name === "bar-HEADLESS-" + output)
  const popup = windows.find((w) => w.name === "bar-popup-HEADLESS-" + output + "-" + name)
  const button = name && bar && children(bar).find((w) => w.has_css_class(name))
  switch (cmd) {
    case "list":
      return reply(
        windows
          .filter((w) => w.visible)
          .map((w) => w.name)
          .sort()
          .join(" "),
      )
    case "tray":
      return reply(trayRequest(name, windows, children))
    case "count":
      return reply(String(windows.length))
    case "open":
      button.emit("clicked")
      return reply("ok")
    case "toolbar": {
      const tools = children(bar).filter((w) => w.has_css_class("tool"))
      const clock = tools.at(-1)
      const face = clock.get_child()
      if (!(face instanceof Gtk.DrawingArea) || !face.get_mapped()) return reply("missing clock face")
      if (clock.get_tooltip_text() !== GLib.DateTime.new_now_local().format("%H:%M · %A, %B %-d"))
        return reply("wrong clock tooltip")
      if (tools.some((w) => w.get_allocated_width() !== 34)) return reply("wrong spacing")
      if (tools.slice(0, -1).some((w) => !/^[A-Z][^·]+ · \S/.test(w.get_tooltip_text() ?? "")))
        return reply("missing tooltip")
      const order = name.split(",")
      return reply(
        tools.length === order.length && tools.every((w, i) => w.has_css_class(order[i]))
          ? "ok"
          : "wrong order",
      )
    }
    case "calendar": {
      const widgets = children(popup)
      const calendar = widgets.find((w) => w instanceof Gtk.Calendar)
      if (!calendar?.get_mapped()) return reply("unmapped")
      const arrows = children(calendar).filter((w) => w instanceof Gtk.Button)
      if (arrows.length !== 4 || arrows.some((b) => b.get_width() > 28 || b.get_width() < 20))
        return reply("wrong navigation size")
      const text = (key) => widgets.find((w) => w.has_css_class(key))?.get_label()
      const time = text("clock-time")
      if (
        !/^\d\d:\d\d:\d\d$/.test(time) ||
        !/ · UTC[+-]\d\d:\d\d$/.test(text("clock-zone")) ||
        !/^Week \d\d$/.test(text("clock-week"))
      )
        return reply("wrong clock details")
      return reply(time)
    }
    case "widen":
      popup.get_child().set_size_request(Number(widthRequest), -1)
      return reply("ok")
    case "alignment": {
      if (!popup.get_mapped()) return reply("unmapped")
      const [ok, bounds] = button.compute_bounds(bar)
      const width = popup.get_width()
      const right = bar.get_width() - popup.margin_right
      if (!ok || width < 260 || right > bar.get_width() || right < width) return reply("outside")
      if (right - width === bounds.get_x()) return reply("left")
      if (right === bounds.get_x() + bounds.get_width()) return reply("right")
      return reply("misaligned")
    }
    case "fine-tune":
    case "slider": {
      const slider = children(popup).find((w) => w instanceof Gtk.Scale)
      if (!slider) return reply("missing")
      if (cmd === "fine-tune") {
        // Exercise GTK's long-press styling without relying on pointer timing.
        slider.add_css_class("fine-tune")
        const clock = slider.get_frame_clock()
        const id = clock.connect("after-paint", () => {
          clock.disconnect(id)
          slider.remove_css_class("fine-tune")
          reply("ok")
        })
        return
      }
      if (!slider.get_sensitive()) return reply("disabled")
      if (value === undefined) return reply(String(Math.round(slider.get_value() * 100)))
      slider.emit("change-value", Gtk.ScrollType.JUMP, Number(value) / 100)
      return reply("ok")
    }
    case "tip": {
      const tips = windows
        .filter((w) => w.name.startsWith("bar-HEADLESS-"))
        .flatMap(children)
        .filter((w) => w.has_css_class(name))
        .map((w) => w.get_tooltip_text())
      return reply(tips.length === 3 && new Set(tips).size === 1 ? tips[0] || "-" : "-")
    }
    case "icon-width":
      if (!button?.get_next_sibling()?.has_css_class(value)) return reply("misplaced")
      if (button.get_child().get_layout().get_unknown_glyphs_count()) return reply("missing glyph")
      return reply(String(button.get_width()))
    case "icon-color":
      return reply(button?.get_child().get_color().to_string() ?? "missing")
    case "icons":
      return reply(
        windows
          .filter((w) => w.name.startsWith("bar-HEADLESS-"))
          .flatMap(children)
          .filter((w) => w.has_css_class(name))
          .map((w) => w.get_child().get_label())
          .join(","),
      )
    case "labels":
      return reply(
        children(popup)
          .map((w) => w.get_label?.())
          .filter(Boolean)
          .join("|"),
      )
    case "label-color": {
      const label = children(popup).find((w) => w instanceof Gtk.Label && w.get_label() === value)
      return reply(label?.get_color().to_string() ?? "missing")
    }
    case "workspaces":
    case "focus":
      return reply(
        children(bar)
          .filter((w) => w.has_css_class(cmd === "focus" ? "focused" : name))
          .map((w) => w.get_child().get_label())
          .join(",") || "-",
      )
    case "scans":
      return reply(String(scans))
    case "choice": {
      const panel = windows.find((w) => w.visible && w.name.startsWith("bar-popup-"))
      const choice = children(panel).find((w) => w.get_label?.() === name)
      if (!choice) return reply("missing")
      if (!choice.get_parent().get_visible()) return reply("hidden")
      if (!choice.get_parent().is_sensitive()) return reply("disabled")
      choice.get_parent().emit("clicked")
      return reply("ok")
    }
    case "network":
      online = name === "up"
      bus.emit_signal(
        null,
        "/station",
        "org.freedesktop.DBus.Properties",
        "PropertiesChanged",
        new GLib.Variant("(sa{sv}as)", [iwd + ".Station", {}, []]),
      )
      bus.emit_signal(
        null,
        "/org/freedesktop/network1",
        "org.freedesktop.DBus.Properties",
        "PropertiesChanged",
        new GLib.Variant("(sa{sv}as)", [network + ".Manager", {}, []]),
      )
      return reply("ok")
    case "presentation":
    case "history":
      if (cmd === "presentation") presentation = name
      else recording = name === "on"
      for (const service of cmd === "presentation" ? [presentationUnit, gammastepUnit] : [historyUnit]) {
        bus.emit_signal(
          null,
          "/org/freedesktop/systemd1/unit/" + service.replaceAll("-", "_2d").replaceAll(".", "_2e"),
          "org.freedesktop.DBus.Properties",
          "PropertiesChanged",
          new GLib.Variant("(sa{sv}as)", [systemd + ".Unit", {}, []]),
        )
      }
      return reply("ok")
    case "awake":
      awake = name === "on"
      bus.emit_signal(
        null,
        "/org/freedesktop/systemd1",
        systemd + ".Manager",
        awake ? "UnitNew" : "UnitRemoved",
        new GLib.Variant("(so)", [unit, "/"]),
      )
      return reply("ok")
    case "pss":
      return reply(
        new TextDecoder()
          .decode(GLib.file_get_contents("/proc/self/smaps_rollup")[1])
          .match(/^Pss:\s+(\d+)/m)[1],
      )
    default:
      return reply("unknown")
  }
}
