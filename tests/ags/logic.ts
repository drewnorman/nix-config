import "./power"
import assert from "node:assert/strict"
import { workspaceSlots, workspaceKey, swayEvent } from "../../home/drew/config/ags/lib/workspaces"
import { terminalModes } from "../../home/drew/config/ags/lib/terminals"
import { linkStatus, wifiStatus, activeStation } from "../../home/drew/config/ags/lib/network"
import { parseStatus, parseTailscaleStatus } from "../../home/drew/config/ags/lib/status"
import {
  cpuSample,
  cpuUsage,
  memoryUsage,
  cpuSensor,
  temperature,
  batteryIcon,
  capacity,
  failedServiceCount,
  fanSpeeds,
  kernelReboot,
  zramUsage,
} from "../../home/drew/config/ags/lib/metrics"

const owners = [
  { num: 1, output: "A" },
  { num: 2, output: "B" },
  { num: 3, output: "C" },
]
for (const count of [1, 2, 3]) {
  const outputs = owners.slice(0, count).map(({ output }) => ({ name: output, active: true }))
  const workspaces = [
    { num: 1, visible: true, focused: true },
    { num: 2, urgent: true },
    { num: 3, representation: "H[foot]" },
  ]
  const all = outputs.flatMap((o) => workspaceSlots({ outputs, workspaces }, owners, o.name))
  assert.deepEqual(all.map((w) => w.num).sort(), [1, 2, 3])
  for (const flag of ["visible", "focused", "urgent", "nonEmpty"] as const)
    assert.notEqual(workspaceKey(all[0]), workspaceKey({ ...all[0], [flag]: !all[0][flag] }))
  assert.equal(workspaceSlots({ outputs, workspaces: [{ num: 1 }] }, owners, "A").length, 0)
}
// Actual placement wins for a reconnected monitor, fallback or manual move.
for (const output of ["DP-5", "A", "B"]) {
  const active = ["B", "DP-5", "A"]
  const state = {
    outputs: active.map((name) => ({ name, active: true })),
    workspaces: [{ num: 3, output, visible: true }],
  }
  assert.deepEqual(
    active.filter((name) => workspaceSlots(state, owners, name).length > 0),
    [output],
  )
}
assert.equal(swayEvent('{"change":"title","container":{}}')?.refresh, false)
for (const change of ["urgent", "move", "new", "close", "floating"])
  assert.equal(swayEvent(JSON.stringify({ change, container: {} }))?.refresh, true)
assert.equal(swayEvent('{"change":"focus","current":{}}')?.refresh, true)
assert.equal(swayEvent("bad"), undefined)
const terminal = (pid: number) => ({ type: "con", app_id: "Alacritty", pid })
for (const change of ["floating", "fullscreen_mode", "move", "new", "close"])
  assert.ok(swayEvent(JSON.stringify({ change, container: terminal(1) }))?.terminals)
assert.equal(swayEvent(JSON.stringify({ change: "title", container: terminal(1) }))?.terminals, false)
assert.deepEqual(
  terminalModes({
    type: "workspace",
    fullscreen_mode: 1,
    nodes: [terminal(1), { type: "con", fullscreen_mode: 1, nodes: [terminal(2)] }, terminal(3)],
    floating_nodes: [
      { nodes: [terminal(4)] },
      { app_id: "drew-project-picker", pid: 5 },
      { app_id: "other-class", pid: 3 },
    ],
  }),
  new Map([
    [1, false],
    [2, true],
    [4, true],
  ]),
)

const virtual = { Name: "veth0", Kind: "veth", Type: "ether", OperationalState: "routable" }
const wifi = { Name: "wlan0", Type: "wlan", OperationalState: "routable" }
const status = (...Interfaces: unknown[]) => linkStatus(JSON.stringify({ Interfaces }))
assert.equal(status(virtual).status, "Disconnected")
assert.equal(status(virtual, wifi).status, "wlan0")
assert.notEqual(status(wifi).icon, status({ ...wifi, Type: "ether" }).icon)
assert.throws(() => linkStatus("invalid"))
const objects = {
  "/station": { "net.connman.iwd.Station": { ConnectedNetwork: "/wifi" } },
  "/wifi": { "net.connman.iwd.Network": { Name: "test", Type: "psk" } },
  "/open": { "net.connman.iwd.Network": { Name: "guest", Type: "open" } },
}
assert.equal(activeStation(objects), "/station")
const result = wifiStatus(objects, "/station", [["/wifi", -6040], ["/open", 0], null, ["/gone", -20]])
assert.equal(result.signal, "-60 dBm")
assert.deepEqual(
  result.networks.map((n) => n.locked),
  [true, false],
)
assert.equal(wifiStatus(objects, "/station", []).ssid, "Disconnected")
assert.throws(() => wifiStatus(objects, "/station", null))
assert.equal(parseTailscaleStatus("null").BackendState, "Unavailable")
assert.deepEqual(parseStatus("bad"), {})

const first = cpuSample("cpu 10 0 0 90 0 0 0 0 3 0")
const next = cpuSample("cpu 30 0 0 150 20 0 0 0 9 0")
assert.equal(cpuUsage(first, next), 20)
assert.equal(cpuUsage(first, first), undefined)
assert.equal(cpuUsage(next, first), undefined)
assert.equal(cpuSample("cpu 3 x"), undefined)
assert.equal(memoryUsage("MemTotal: 100 kB\nMemAvailable: 60 kB"), 40)
assert.equal(memoryUsage("MemTotal: 0 kB"), undefined)
assert.equal(
  cpuSensor([
    { path: "a", type: "acpitz" },
    { path: "b", type: "x86_pkg_temp" },
  ]),
  "b/temp",
)
assert.equal(cpuSensor([]), undefined)
assert.equal(cpuSensor([{ path: "a", type: "TCPU" }]), undefined)
assert.equal(temperature("43800"), 44)
for (const bad of ["", "9x", "-273000"]) assert.equal(temperature(bad), undefined)
assert.equal(fanSpeeds(["0", "3489"]), "0 / 3489 RPM")
assert.equal(fanSpeeds(["", "bad"]), undefined)
const swaps = "/swapfile file 9999 1300 -1\n/dev/zram0 partition 1048576 524288 5"
assert.equal(zramUsage(swaps + "\n/dev/zram1 partition 1048576 0 5"), "0.5 / 2.0 GiB (25%)")
assert.equal(zramUsage("/swapfile file 9999 1300 -1"), undefined)
assert.equal(zramUsage("/dev/zram0 partition 1024 1025 5"), undefined)
assert.equal(capacity(178 * 2 ** 30, 373 * 2 ** 30), "178.0 / 373.0 GiB (48%)")
assert.equal(capacity(1, 0), undefined)
assert.equal(failedServiceCount([[]]), 0)
assert.equal(failedServiceCount(undefined), undefined)
assert.equal(
  failedServiceCount([
    [
      ["bad.service", "", "loaded", "failed"],
      ["ok.service", "", "loaded", "inactive"],
      ["bad.mount", "", "loaded", "failed"],
    ],
  ]),
  1,
)
assert.equal(kernelReboot("/linux/a\n/linux/a"), "Not required")
assert.equal(kernelReboot("/linux/a\n/linux/b"), "Required")
assert.equal(kernelReboot("/linux/a"), undefined)
assert.equal(batteryIcon("0", ""), "?")
assert.notEqual(batteryIcon("0", "15"), batteryIcon("1", "15"))
console.log("AGS logic checks passed")
