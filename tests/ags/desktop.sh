#!/usr/bin/env bash
set -euo pipefail
dir=$(dirname "$0")
if [[ $1 != inner ]]; then
  root=$(mktemp -d)
  trap 'rm -rf "$root"' EXIT
  cp -rL "$AGS_CONFIG" "$root/ags"
  chmod -R u+w "$root/ags"
  cp "$1" "$root/ags/style.scss"
  cp "$2" "$root/alacritty.toml"
  cp "$4" "$root/mako.conf"
  echo "export const tiledOpacity = $3" >"$root/ags/terminal-theme.ts"
  cp "$dir/fixture.ts" "$dir/tray.ts" "$root/ags/"
  sed -i 's|from "gi://AstalTray"|from "../tray"|' "$root/ags/widgets/Tray.tsx"
  sed -i '1iimport { requestHandler } from "./fixture"
    /^app.start({/a\  requestHandler,' "$root/ags/app.tsx"
  # Exercise the real confirmation state, but never dispatch power commands.
  session="$root/ags/widgets/Session.tsx"
  sed -i 's/run(command)$/throw Error("Unexpected session power action")/' "$session"
  grep -q 'Unexpected session power action' "$session"
  # Route profile helpers to this fixture only. No real clipboard or lock commands.
  sed -i '/^export const command =/c\export const command = (name: string) => [GLib.get_home_dir() + "/bin/" + name]' "$root/ags/lib/commands.ts"
  grep -Fq 'GLib.get_home_dir() + "/bin/"' "$root/ags/lib/commands.ts"
  mkdir "$root/bin"
  ln -s "$(command -v alacritty)" "$root/bin/alacritty"
  printf '#!%s\n' "$BASH" >"$root/bin/clipboard-history"
  cat >>"$root/bin/clipboard-history" <<'MOCK'
echo "$1" >> "$HOME/history-actions"
MOCK
  chmod +x "$root/bin/clipboard-history"
  # Only the manual DND operations talk to a real service (the private Mako).
  printf '#!%s\n' "$BASH" >"$root/bin/presentation-mode"
  cat >>"$root/bin/presentation-mode" <<'MOCK'
case "$1" in
  dnd-on|dnd-off) exec "$PRESENTATION_BIN" "$1" ;;
  start|stop|recover) echo "$1" >> "$HOME/presentation-actions" ;;
  *) exit 1 ;;
esac
MOCK
  printf '#!%s\n' "$BASH" >"$root/bin/gammastep-status"
  cat >>"$root/bin/gammastep-status" <<'MOCK'
if [[ -e $XDG_RUNTIME_DIR/drew-presentation/restore-gammastep ]]; then
  echo '{"running":false}'
else
  echo '{"running":true}'
fi
MOCK
  chmod +x "$root/bin/presentation-mode" "$root/bin/gammastep-status"
  # Use a distinct config name so the host's Pulse drop-ins cannot load too.
  mkdir -p "$root/config/pipewire/isolated.conf.d"
  cp "$PULSE_CONFIG" "$root/config/pipewire/isolated.conf"
  cp "$OBS_CONFIG" "$root/config/pipewire/isolated.conf.d/90-obs-bus.conf"
  # The child can only see the disposable session and synthetic audio devices.
  env -i PATH="$PATH" HOME="$root" USER="$(id -un)" XDG_RUNTIME_DIR="$root" \
    XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache" XDG_STATE_HOME="$root/state" \
    SWAY_BIN="$SWAY_BIN" PRESENTATION_BIN="${PRESENTATION_BIN:?}" \
    GTK_USE_PORTAL=0 GDK_BACKEND=wayland GSK_RENDERER=cairo GTK_A11Y=none \
    dbus-run-session --config-file="$dir/private.conf" -- bash "$0" inner
  exit
fi
[[ $HOME == "$XDG_RUNTIME_DIR" && -f $HOME/ags/fixture.ts && ! -e $HOME/pipewire-0 ]]
cd "$HOME"
export PIPEWIRE_DEBUG=0 WIREPLUMBER_DEBUG=0
exec 2> >(grep -v "mod.rt" >&2)
export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
export PULSE_SERVER="unix:$HOME/pulse/native"
export PIPEWIRE_RUNTIME_DIR="$HOME" PIPEWIRE_REMOTE=pipewire-0
pids=()
cleanup() {
  if [[ $? != 0 ]]; then tail -n 35 ./*.log || true; fi
  kill "${pids[@]}" 2>/dev/null || true
  wait "${pids[@]}" 2>/dev/null || true
}
trap cleanup EXIT
until_true() {
  for _ in {1..80}; do
    if [[ -n ${ags_pid:-} ]] && ! kill -0 "$ags_pid" 2>/dev/null; then return 1; fi
    if "$@"; then return 0; fi
    sleep .08
  done
  echo "Timed out waiting for $*" >&2
  return 1
}
echo 'output * mode 1280x720' >config.sway
WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=3 WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 "$SWAY_BIN" -c "$HOME/config.sway" >sway.log 2>&1 &
s=$!
pids+=("$s")
export SWAYSOCK="$HOME/sway-ipc.$UID.$s.sock"
until_true test -S "$SWAYSOCK"
WAYLAND_DISPLAY=$(find "$HOME" -maxdepth 1 -type s -name 'wayland-*' -printf '%f' -quit)
export WAYLAND_DISPLAY
test -S "$WAYLAND_DISPLAY"
pipewire >pw.log 2>&1 &
pids+=("$!")
until_true test -S "$HOME/pipewire-0"
wireplumber -p policy >wp.log 2>&1 &
pids+=("$!")
device() {
  pw-cli create-node adapter "{
    factory.name=support.null-audio-sink node.name=$1 media.class=Audio/$2
    node.description=\"${3:-$1}\" ${4:+node.nick=\"$4\"}
    object.linger=true audio.position=[ FL FR ]
  }"
}
chipset="Shared High Definition Audio Chipset"
device Speakers Sink "$chipset Speaker" "Speaker"
device HDMI Sink "$chipset HDMI / DisplayPort 1 Output (Stereo)" "HDMI / DisplayPort 1 Output"
device_id() { wpctl status -n | awk -v name="$1" '$0 ~ " "name" " {for(i=1;i<=NF;i++)if($i~/^[0-9]+\.$/){sub(/\./,"",$i);print $i}}'; }
select_device() {
  local id
  id=$(device_id "$1")
  [[ $id =~ ^[0-9]+$ ]] && wpctl set-default "$id"
}
until_true select_device Speakers
# Reproduce activation while an existing, transparent terminal is floating.
swaymsg -q 'focus output HEADLESS-1; workspace number 7'
LIBGL_ALWAYS_SOFTWARE=1 alacritty --config-file "$HOME/alacritty.toml" -e sleep 60 >terminal.log 2>&1 &
terminal=$!
pids+=("$terminal")
terminal_ready() { swaymsg -rt get_tree | jq -e "any(.. | objects; .pid == $terminal)" >/dev/null; }
until_true terminal_ready
swaymsg -q "[pid=$terminal] floating enable"
ags run "$HOME/ags/app.tsx" >ags.log 2>&1 &
ags_pid=$!
pids+=("$ags_pid")
request() { timeout 2 ags request "$@"; }
matches() {
  local expected=$1; shift
  [[ $(request "$@" 2>/dev/null) == "$expected" ]]
}
includes() {
  local expected=$1; shift
  [[ $(request "$@" 2>/dev/null) == *"$expected"* ]]
}
open() { matches ok open "$1"; }
triple='bar-HEADLESS-1 bar-HEADLESS-2 bar-HEADLESS-3'
until_true matches "$triple" list
until_true matches 48 count
until_true matches 7 focus
timeout 20 python3 -B "$dir/terminals.py"
kill "$terminal"
wait "$terminal" || true
unset 'pids[-2]'
gtk4-demo >client.log 2>&1 &
client=$!
pids+=("$client")
until_true matches 7 workspaces non-empty
subscriber() {
  local pid
  while read -r pid; do
    if grep -zFxq "SWAYSOCK=$SWAYSOCK" "/proc/$pid/environ" 2>/dev/null; then echo "$pid"; fi
  done < <(pgrep -f '^swaymsg -r -m -t subscribe')
}
old=$(subscriber)
[[ $old =~ ^[0-9]+$ ]]
kill "$old"
replaced() {
  local new
  new=$(subscriber)
  [[ $new =~ ^[0-9]+$ && $new != "$old" ]]
}
until_true replaced
swaymsg -q 'workspace number 4'
until_true matches 4 focus
until_true matches 7 workspaces non-empty
kill "$client"
wait "$client" 2>/dev/null || true
unset 'pids[-1]'
until_true matches - workspaces non-empty
matches ok open clipboard 2
until_true matches left alignment clipboard 2
matches ok widen clipboard 2 500
until_true matches right alignment clipboard 2
open clock
until_true includes bar-popup-HEADLESS-1-clock list
until_true matches right alignment clock
until_true includes ":" calendar clock
initial_time=$(request calendar clock)
clock_advanced() {
  local current
  current=$(request calendar clock)
  [[ $current =~ ^[0-9]{2}:[0-9]{2}:[0-9]{2}$ && $current != "$initial_time" ]]
}
until_true clock_advanced
swaymsg -q output HEADLESS-1 disable
until_true matches 'bar-HEADLESS-2 bar-HEADLESS-3' list
until_true matches 32 count
swaymsg -q output HEADLESS-2 disable
until_true matches 'bar-HEADLESS-3' list
until_true matches 16 count
swaymsg -q 'output HEADLESS-1 enable; output HEADLESS-2 enable'
until_true matches "$triple" list
swaymsg -q 'focus output HEADLESS-1'
until_true matches 48 count
# The two controls must track independent defaults on every bar.
open microphone
until_true matches disabled slider microphone
device TestMic Source "$chipset Digital Microphone" "Digital Microphone"
until_true select_device TestMic
wpctl set-volume @DEFAULT_AUDIO_SINK@ 50%
wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 39%
until_true matches 39 slider microphone
until_true matches 'Audio output · Speaker · 50% · Unmuted' tip speaker
until_true matches 'Audio input · Digital Microphone · 39% · Unmuted' tip microphone
until_true matches '󰖀,󰖀,󰖀' icons speaker
until_true matches '󰍬,󰍬,󰍬' icons microphone
open speaker
until_true includes 'Output|Mute|Default|Speaker|' labels speaker
until_true includes '* Speaker' labels speaker
matches ok fine-tune speaker
[[ $(request labels speaker) != *Input* ]]
matches ok choice Mute
until_true matches 'Audio output · Speaker · 50% · Muted' tip speaker
until_true matches '󰖁,󰖁,󰖁' icons speaker
matches '󰍬,󰍬,󰍬' icons microphone
open microphone
until_true matches "$triple bar-clickout-HEADLESS-1 bar-clickout-HEADLESS-2 bar-clickout-HEADLESS-3 bar-popup-HEADLESS-1-microphone" list
until_true includes 'Input|Mute|Default|Digital Microphone|' labels microphone
until_true includes '* Digital Microphone' labels microphone
[[ $(request labels microphone) != *Output* ]]
matches ok choice Mute
until_true matches 'Audio input · Digital Microphone · 39% · Muted' tip microphone
until_true matches '󰍭,󰍭,󰍭' icons microphone
matches '󰖁,󰖁,󰖁' icons speaker
matches ok choice Mute
until_true matches '󰍬,󰍬,󰍬' icons microphone
open speaker
matches ok choice 'HDMI / DisplayPort 1 Output'
until_true includes 'Default|HDMI / DisplayPort 1 Output|' labels speaker
until_true includes '* HDMI / DisplayPort 1 Output' labels speaker
until_true includes 'Audio output · HDMI / DisplayPort 1 Output' tip speaker
# Exercise the host's actual module arguments, including nested description quotes.
pipewire-pulse -c isolated.conf >pulse.log 2>&1 &
pids+=("$!")
obs_ready() {
  pactl -f json list sinks | jq -e '[.[] | select(.name == "obs_bus" or .description == "OBS Bus") | [.name, .description]] == [["obs_bus", "OBS Bus"]]' >/dev/null &&
    pactl -f json list sources | jq -e '[.[] | select(.name == "obs_mic" or .description == "OBS Mic") | [.name, .description]] == [["obs_mic", "OBS Mic"]]' >/dev/null &&
    pactl list short sources | grep -Fq 'obs_bus.monitor' &&
    pw-link -l | grep -A1 '^obs_bus:monitor_FL$' | grep -Fq 'input.obs_mic:input_FL' &&
    pw-link -l | grep -A1 '^obs_bus:monitor_FR$' | grep -Fq 'input.obs_mic:input_FR'
}
until_true test -S "$HOME/pulse/native"
until_true obs_ready
until_true includes 'OBS Bus' labels speaker
matches ok choice 'OBS Bus'
until_true includes '* OBS Bus' labels speaker
until_true includes 'Default|OBS Bus|' labels speaker
until_true matches 'Audio output · OBS Bus · 100% · Unmuted' tip speaker
[[ $(pactl get-default-sink) == obs_bus ]]
open microphone
device obs_bus.monitor Source 'Monitor of OBS Bus'
device virtual_mic Source/Virtual 'Virtual Mic'
until_true includes 'Virtual Mic' labels microphone
[[ $(request labels microphone) != *'OBS Bus'* ]]
matches ok choice 'Virtual Mic'
until_true includes '* Virtual Mic' labels microphone
until_true includes 'Audio input · Virtual Mic' tip microphone
matches ok choice 'OBS Mic'
until_true includes '* OBS Mic' labels microphone
until_true includes 'Default|OBS Mic|' labels microphone
[[ $(pactl get-default-source) == obs_mic ]]
matches ok choice Mute
until_true matches '󰍭,󰍭,󰍭' icons microphone
until_true matches 'Audio input · OBS Mic · 100% · Muted' tip microphone
until_true matches 'Audio output · OBS Bus · 100% · Unmuted' tip speaker
[[ $(pactl get-source-mute obs_mic) == 'Mute: yes' ]]
# Adjusting a muted input must leave the other endpoints and mute state alone.
matches ok fine-tune microphone
matches ok slider microphone 63
until_true matches 'Audio input · OBS Mic · 63% · Muted' tip microphone
matches '󰍭,󰍭,󰍭' icons microphone
matches 'Audio output · OBS Bus · 100% · Unmuted' tip speaker
[[ $(wpctl get-volume @DEFAULT_AUDIO_SOURCE@) == 'Volume: 0.63 [MUTED]' ]]
select_device TestMic
until_true matches 'Audio input · Digital Microphone · 39% · Unmuted' tip microphone
until_true includes 'Default|Digital Microphone|' labels microphone
until_true matches 39 slider microphone
matches ok slider microphone 54
until_true matches 'Audio input · Digital Microphone · 54% · Unmuted' tip microphone
wpctl set-volume @DEFAULT_AUDIO_SOURCE@ 39%
until_true matches 39 slider microphone
matches ok choice 'OBS Mic'
until_true matches 63 slider microphone
until_true matches 'Audio input · OBS Mic · 63% · Muted' tip microphone
matches ok slider microphone 105
until_true matches 'Audio input · OBS Mic · 100% · Muted' tip microphone
select_device TestMic
until_true matches 'Audio input · Digital Microphone · 39% · Unmuted' tip microphone
open microphone
until_true matches "$triple" list
open network
until_true includes fixture0 labels network
until_true matches 'Network · Ethernet' tip network
until_true includes "Fixture Wi-Fi|Signal|-54 dBm" labels network
matches 0 scans
matches ok choice "Scan Wi-Fi"
until_true matches 1 scans
matches ok network down
until_true includes Disconnected labels network
until_true matches 'Network · Disconnected' tip network
until_true includes "SSID|Disconnected" labels network
matches ok network up
until_true includes "SSID|Fixture Wi-Fi" labels network
until_true includes fixture0 labels network
until_true matches 'Network · Ethernet' tip network
open session
until_true includes 'Enable keep awake' labels session
lock=$(request label-color session Lock)
reboot=$(request label-color session Reboot)
shutdown=$(request label-color session Shutdown)
echo "Session label colors: Lock $lock, Reboot $reboot, Shutdown $shutdown"
[[ $lock != missing && $shutdown != missing && $reboot == "$shutdown" && $lock != "$shutdown" ]]
for action in Reboot Shutdown; do
  matches ok choice "$action"
  until_true matches "$shutdown" label-color session "Confirm ${action,,}"
  open session
  until_true matches "$triple" list
  open session
  until_true matches "$shutdown" label-color session "$action"
done
matches "󰍃,󰍃,󰍃" icons session
matches ok awake on
until_true includes 'Disable keep awake' labels session
matches "󰍃,󰍃,󰍃" icons session
if includes 'clipboard' labels session; then exit 1; fi
matches '󱘛,󱘛,󱘛' icons clipboard
matches 'Clipboard history · Off' tip clipboard
width=$(request icon-width clipboard notifications)
[[ $width =~ ^[1-9][0-9]*$ ]]
foreground=$(request icon-color session)
[[ $foreground != missing ]]
matches "$foreground" icon-color clipboard
open clipboard
until_true includes 'Start clipboard history' labels clipboard
matches hidden choice 'Open history · Alt+V'
matches hidden choice 'Clear history and keep recording'
matches ok choice 'Start clipboard history'
until_true grep -qx start history-actions
matches ok history on
until_true matches 'Clipboard history · On' tip clipboard
matches '󰅌,󰅌,󰅌' icons clipboard
matches "$width" icon-width clipboard notifications
matches "$foreground" icon-color clipboard
echo "Clipboard icons share width $width and foreground $foreground"
matches "󰍃,󰍃,󰍃" icons session
matches ok choice 'Clear history and keep recording'
until_true grep -qx clear history-actions
matches ok choice 'Open history · Alt+V'
until_true matches "$triple" list
until_true grep -qx pick history-actions
open clipboard
until_true matches ok choice 'Stop and erase clipboard history'
until_true grep -qx stop history-actions
[[ $(<history-actions) == $'start\nclear\npick\nstop' ]]
matches ok history off
until_true matches 'Clipboard history · Off' tip clipboard
matches '󱘛,󱘛,󱘛' icons clipboard
matches "$width" icon-width clipboard notifications
matches "$foreground" icon-color clipboard
matches "󰍃,󰍃,󰍃" icons session
open session
until_true includes 'Disable keep awake' labels session
matches ok awake off
until_true includes 'Enable keep awake' labels session
matches "󰍃,󰍃,󰍃" icons session
open session
until_true matches "$triple" list
open power
until_true includes 'TLP profile' labels power
open performance
until_true matches "" labels power
until_true includes 'Failed system services|0|Failed user services|0' labels performance
until_true includes 'GiB (' labels performance
open performance
until_true matches "" labels performance
# Real Mako on this private bus, with no access to the host notification service.
open notifications
until_true matches 'Notifications · Unavailable' tip notifications
matches disabled choice 'Dismiss all notifications'
start_mako() {
  mako -c "$HOME/mako.conf" >mako.log 2>&1 &
  daemon=$!
  pids+=("$daemon")
  until_true matches 'Notifications · Enabled' tip notifications
}
start_mako
matches '󰂜,󰂜,󰂜' icons notifications
matches "$width" icon-width notifications presentation
matches ok choice 'Restore last notification'
makoctl mode -a unrelated >/dev/null
until_true matches ok choice 'Enable Do Not Disturb'
until_true matches 'Notifications · Do Not Disturb' tip notifications
matches '󰪑,󰪑,󰪑' icons notifications
matches "$width" icon-width notifications presentation
matches ok choice 'Disable Do Not Disturb'
until_true matches 'Notifications · Enabled' tip notifications
makoctl mode | grep -Fx unrelated
makoctl mode -a do-not-disturb >/dev/null
until_true matches '󰪑,󰪑,󰪑' icons notifications
makoctl mode -r do-not-disturb >/dev/null
until_true matches '󰂜,󰂜,󰂜' icons notifications
matches ok widen notifications 1 390
until_true matches left alignment notifications
notify-send -t 0 'First synthetic notification'
# The banner starts 16 px below the 30 px bar, clear of the right-hand popup.
separate_panels() {
  grim -o HEADLESS-1 -t ppm - | python3 -I -c '
import sys
_, width, height, _, pixels = sys.stdin.buffer.read().split(maxsplit=4)
width, height = int(width), int(height)

def occupied(y):
    row = pixels[y * width * 3:(y + 1) * width * 3]
    return [x for x in range(width) if row[x * 3:x * 3 + 3] != row[:3]]

top = 30 + 16
row = occupied(top)
banner = [x for x in row if x < width // 2]
popup = [x for x in row if x >= width // 2]
if 16 in occupied(top - 1) or banner != list(range(16, 16 + 340)) or len(popup) < 390:
    sys.exit(1)
'
}
until_true separate_panels
notify-send -t 0 'Second synthetic notification'
matches ok choice 'Dismiss all notifications'
empty_list() { [[ -z $(makoctl list) ]]; }
until_true empty_list
matches ok choice 'Restore last notification'
restored() { makoctl list | grep -Fq 'synthetic notification'; }
until_true restored
kill "$daemon"
wait "$daemon" || [[ $? == 143 ]]
unset 'pids[-1]'
until_true matches 'Notifications · Unavailable' tip notifications
start_mako
# Drive the two simulated user units separately from the real Mako modes.
open session
matches ok awake on
until_true includes 'Disable keep awake' labels session
matches "$width" icon-width session power
if includes 'Presentation mode' labels session; then exit 1; fi
open presentation
until_true matches 'Presentation mode · Off' tip presentation
matches '󱠍,󱠍,󱠍' icons presentation
matches "$width" icon-width presentation tailscale
matches "$foreground" icon-color presentation
until_true matches ok choice 'Enable presentation mode'
until_true grep -qx start presentation-actions
mkdir -p drew-presentation
touch drew-presentation/restore-gammastep
makoctl mode -a drew-presentation >/dev/null
matches ok presentation active
until_true matches 'Presentation mode · Active' tip presentation
matches '󰐯,󰐯,󰐯' icons presentation
matches "$width" icon-width presentation tailscale
until_true matches "$foreground" icon-color presentation
matches '󰍃,󰍃,󰍃' icons session
includes 'Automatic locking paused' labels presentation
open display
until_true includes 'Paused for presentation' labels display
matches disabled choice 'Toggle Gammastep'
open notifications
until_true matches 'Notifications · Presentation mode' tip notifications
matches '󰪑,󰪑,󰪑' icons notifications
matches ok choice 'Enable Do Not Disturb'
until_true matches 'Notifications · Presentation mode + DND' tip notifications
# Manual DND alone must not conceal the loss of presentation's own suppression.
makoctl mode -r drew-presentation >/dev/null
open presentation
until_true includes 'Protection incomplete' labels presentation
matches '󰀪,󰀪,󰀪' icons presentation
matches "$width" icon-width presentation tailscale
matches '󰍃,󰍃,󰍃' icons session
makoctl mode -a drew-presentation >/dev/null
until_true matches 'Presentation mode · Active' tip presentation
matches ok choice 'Disable presentation mode'
until_true grep -qx stop presentation-actions
rm drew-presentation/restore-gammastep
makoctl mode -r drew-presentation >/dev/null
matches ok presentation inactive
until_true includes 'Presentation mode|Off' labels presentation
matches '󱠍,󱠍,󱠍' icons presentation
until_true matches "$foreground" icon-color presentation
matches '󰍃,󰍃,󰍃' icons session
matches 'Notifications · Do Not Disturb' tip notifications
open session
until_true includes 'Disable keep awake' labels session
open display
until_true includes 'Running' labels display
open presentation
matches ok presentation failed
until_true matches ok choice 'Recover presentation mode'
until_true grep -qx recover presentation-actions
[[ $(<presentation-actions) == $'start\nstop\nrecover' ]]
matches ok presentation inactive
matches ok awake off
until_true includes 'Presentation mode|Off' labels presentation
open notifications
until_true matches ok choice 'Disable Do Not Disturb'
until_true matches 'Notifications · Enabled' tip notifications
open notifications
until_true matches "$triple" list
# shellcheck disable=SC1091
source "$dir/tray.sh"
matches ok tray add
until_true matches 3 tray bars
until_true matches ok toolbar tray,clipboard,notifications,presentation,tailscale,network,microphone,speaker,bluetooth,display,performance,session,power,clock
for batch in {1..6}; do
  for _ in {1..5}; do
    for panel in power performance presentation notifications tray speaker microphone network clipboard clock; do open "$panel"; done
    open clock
  done
  until_true matches "$triple" list
  until_true matches 48 count
  pss=$(request pss)
  [[ $pss =~ ^[0-9]+$ ]]
  echo "After $((batch * 5)) cycles, AGS PSS is $pss KiB"
  # Compare warmed batches in the same process. Allow renderer and shared-page noise.
  if ((batch == 2)); then warm=$pss; fi
  if ((batch == 6 && pss > warm + 16384)); then
    echo "Popup memory grew by more than 16 MiB after warm-up" >&2
    exit 1
  fi
done
matches 1 scans
if grep -Ei 'JS ERROR|CRITICAL|uncaught|Theme parser error|Unhandled promise|GtkGizmo .*reported min (height|width) -' ags.log; then exit 1; fi
echo 'Desktop checks passed'
