#!/usr/bin/env bash
# Run from this checkout in Sway. Redirect stdout outside the repository.
set -euo pipefail
seconds=${1:-30}
[[ $seconds =~ ^[1-9][0-9]*$ ]] || {
  echo "Expected a positive sample duration in seconds" >&2; exit 2
}

time evaluated=$(nix eval --no-write-lock-file --json .#nixosConfigurations.x1c-g9.config \
  --apply "$(cat tests/workstation-baseline.nix)")
time nix build --no-write-lock-file --no-link .#nixosConfigurations.x1c-g9.config.system.build.toplevel

ags_sample() {
  local group
  group=$(systemctl --user show ags.service -p ControlGroup --value)
  {
    systemctl --user show ags.service -p CPUUsageNSec -p MemoryCurrent -p TasksCurrent -p MainPID
    if [[ -n $group && -r /sys/fs/cgroup$group/cgroup.procs ]]; then
      echo "Processes=$(wc -l <"/sys/fs/cgroup$group/cgroup.procs")"
    fi
  } | jq -Rn '[inputs | split("=") | {(.[0]): (.[1] | tonumber)}] | add'
}

outputs() {
  swaymsg -r -t get_outputs | jq 'map({name, active, rect, scale, current_mode})'
}

start=$(outputs)
before=$(ags_sample)
sleep "$seconds"
after=$(ags_sample)
end=$(outputs)
jq -Sn --argjson config "$evaluated" --argjson before "$before" --argjson after "$after" \
  --argjson start "$start" --argjson end "$end" --argjson seconds "$seconds" \
  --arg booted "$(readlink -f /run/booted-system)" --arg active "$(readlink -f /run/current-system)" \
  --arg mako "$(systemctl --user show mako.service -p ActiveState --value)" \
  --arg thermald "$(systemctl show thermald.service -p ActiveState --value)" '
    {config: $config, live: {$booted, $active, $mako, $thermald, outputs: { $start, $end },
      ags: {$before, $after, $seconds, cpuPercentOfOneCore:
        (if $before.MainPID != 0 and $before.MainPID == $after.MainPID then
          ($after.CPUUsageNSec - $before.CPUUsageNSec) / ($seconds * 10000000)
        else null end)}}}'
