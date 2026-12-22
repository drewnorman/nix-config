const unavailable = "Unavailable"

function measurement(raw: string) {
  const n = Number(raw)
  if (/^\d+$/.test(raw) && Number.isSafeInteger(n)) return n
}

function threshold(value: number | undefined) {
  return value !== undefined && value <= 100 ? value + "%" : unavailable
}

// TLP 1.10 stores the last applied profile first, then the power source.
function tlpProfile(state: string) {
  const fields = /^([012])\s+[01]$/.exec(state)
  return fields ? ["Performance", "Balanced", "Power saver"][Number(fields[1])] : unavailable
}

function runtime(status: string, energy: number | undefined, rate: number | undefined) {
  if (status !== "Discharging") return "—"
  if (!energy || !rate) return unavailable
  // Linux reports energy in µWh and power in µW.
  const minutes = Math.floor((60 * energy) / rate)
  if (!minutes) return "< 1 min"
  const hours = Math.floor(minutes / 60)
  return (hours ? hours + " h " : "") + (minutes % 60) + " min"
}

export function powerDetails(status: string, read: (path: string) => string) {
  const battery = (name: string) => measurement(read("/sys/class/power_supply/BAT0/" + name))
  const rate = battery("power_now")
  const full = battery("energy_full")
  const design = battery("energy_full_design")
  const start = battery("charge_control_start_threshold")
  return {
    runtime: runtime(status, battery("energy_now"), rate),
    rate: rate === undefined ? unavailable : (rate / 1_000_000).toFixed(2) + " W",
    health: full && design ? Math.round((100 * full) / design) + "%" : unavailable,
    cycles: battery("cycle_count")?.toString() ?? unavailable,
    start: start === 0 ? "Disabled" : threshold(start),
    stop: threshold(battery("charge_control_end_threshold")),
    tlp: tlpProfile(read("/run/tlp/last_pwr")),
    firmware: read("/sys/firmware/acpi/platform_profile") || unavailable,
  }
}
