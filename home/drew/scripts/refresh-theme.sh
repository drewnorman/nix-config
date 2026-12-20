#!/usr/bin/env bash
set -euo pipefail

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}"
variant_file="$state_dir/drew-theme"
session_file="$state_dir/drew-theme-session"
signature="$GTK_HASH:$SWAY_HASH:$TMUX_HASH:$MAKO_HASH:$AGS_HASH"

# The old marker used a hand-maintained version. A changed layout automatically
# refreshes all components on the first graphical activation.
old_gtk="" old_sway="" old_tmux="" old_mako="" old_ags=""
if [[ -r $session_file ]]; then
  IFS=: read -r old_gtk old_sway old_tmux old_mako old_ags <"$session_file" || true
  if [[ $(<"$session_file") == "$signature" && -r $variant_file && $(<"$variant_file") == "$DREW_THEME_VARIANT" ]]; then
    exit 0
  fi
fi

save() {
  local tmp
  tmp=$(mktemp "$1.XXXXXXXX")
  printf '%s\n' "$2" >"$tmp"
  mv -f "$tmp" "$1"
}

mkdir -p "$state_dir"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
if [[ ! -S ${SWAYSOCK:-} ]]; then
  unset SWAYSOCK
  for candidate in "$XDG_RUNTIME_DIR"/sway-ipc.*.sock; do
    if [[ -S $candidate ]]; then
      export SWAYSOCK="$candidate"
      break
    fi
  done
fi

# Before login programs will start with the new files. Leave a pending
# session refresh if an activation occurs without access to the user bus.
if [[ -z ${SWAYSOCK:-} || ! -S $XDG_RUNTIME_DIR/bus ]]; then
  save "$variant_file" "$DREW_THEME_VARIANT"
  rm -f "$session_file"
  exit 0
fi

trap 'echo "Theme refresh failed at line $LINENO, retry on next activation" >&2' ERR
# A partial update must also be retried if the next activation is a rollback.
rm -f "$session_file"
if [[ $GTK_HASH != "$old_gtk" ]]; then
  dbus-update-activation-environment --systemd DREW_THEME DREW_THEME_NAME DREW_THEME_VARIANT GTK_THEME
fi
if [[ $SWAY_HASH != "$old_sway" ]]; then
  swaymsg -q reload
fi
if [[ $TMUX_HASH != "$old_tmux" ]] && tmux has-session 2>/dev/null; then
  tmux source-file "$HOME/.config/tmux/tmux.conf" \; \
    set-environment -g DREW_THEME_VARIANT "$DREW_THEME_VARIANT" \; \
    set-environment -g GTK_THEME "$GTK_THEME"
fi
if [[ $MAKO_HASH != "$old_mako" ]] && systemctl --user is-active --quiet mako.service; then
  makoctl reload
fi
if [[ $AGS_HASH != "$old_ags" ]]; then
  systemctl --user try-restart ags.service
fi

save "$variant_file" "$DREW_THEME_VARIANT"
save "$session_file" "$signature"
