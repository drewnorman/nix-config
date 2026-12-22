import assert from "node:assert/strict"
import { powerDetails } from "../../home/drew/config/ags/lib/power"

const battery = "/sys/class/power_supply/BAT0/"
const sample: Record<string, string> = {
  [battery + "energy_now"]: "37500000",
  [battery + "power_now"]: "15000000",
  [battery + "energy_full"]: "45000000",
  [battery + "energy_full_design"]: "50000000",
  [battery + "cycle_count"]: "75",
  [battery + "charge_control_start_threshold"]: "0",
  [battery + "charge_control_end_threshold"]: "100",
  "/run/tlp/last_pwr": "1 0",
  "/sys/firmware/acpi/platform_profile": "performance",
}
const read = (path: string) => sample[path] ?? ""
assert.deepEqual(powerDetails("Discharging", read), {
  runtime: "2 h 30 min",
  rate: "15.00 W",
  health: "90%",
  cycles: "75",
  start: "Disabled",
  stop: "100%",
  tlp: "Balanced",
  firmware: "performance",
})
assert.equal(powerDetails("Charging", read).runtime, "—")
assert.equal(powerDetails("Charging", read).rate, "15.00 W")
sample[battery + "power_now"] = "0"
assert.equal(powerDetails("Not charging", read).rate, "0.00 W")
assert.equal(powerDetails("Discharging", read).runtime, "Unavailable")
sample[battery + "power_now"] = "-100"
sample[battery + "energy_full_design"] = "0"
sample[battery + "cycle_count"] = "0"
sample[battery + "charge_control_start_threshold"] = "40"
sample[battery + "charge_control_end_threshold"] = "101"
const invalid = powerDetails("Discharging", read)
assert.equal(invalid.rate, "Unavailable")
assert.equal(invalid.runtime, "Unavailable")
assert.equal(invalid.health, "Unavailable")
assert.equal(invalid.cycles, "0")
assert.equal(invalid.start, "40%")
assert.equal(invalid.stop, "Unavailable")
for (const value of Object.values(powerDetails("Discharging", () => ""))) assert.equal(value, "Unavailable")
for (const [state, expected] of [
  ["0 1", "Performance"],
  ["2 0", "Power saver"],
  ["3 0", "Unavailable"],
  ["0", "Unavailable"],
  ["1 x", "Unavailable"],
]) {
  sample["/run/tlp/last_pwr"] = state
  assert.equal(powerDetails("Charging", read).tlp, expected)
}
