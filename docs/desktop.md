# Sway desktop

The [Fish login script](../home/drew/config/fish/session.fish) starts Sway on
tty1 once the user bus is ready. Home Manager supplies the
[desktop modules](../home/drew/modules/desktop/) and [Sway bindings](../home/drew/config/sway/config).

## Windows and projects

**Alt** is the Sway modifier. Hold keys joined by `+` together. For example,
hold **Alt+Shift+P** and tap **R** to save a region.

| Keys | Action |
| --- | --- |
| Alt+Return / Alt+D / Alt+P | Open Alacritty / Wofi applications / project picker |
| Alt+Shift+Q | Close the focused window |
| Alt+H/J/K/L | Focus left/down/up/right. Add Shift to move the window |
| Alt+F / Alt+Shift+Space / Alt+Space | Toggle fullscreen / toggle floating / switch focus between floating and tiled windows |
| Alt+R | Enter resize mode. H/J/K/L or arrows resize by 10 px. Escape, Enter or Alt+R exits |
| Alt+Shift+- / Alt+- | Send to scratchpad / show or hide a scratchpad window |
| Alt+1…9 or Alt+0 | Select workspace 1…9 or 10. Add Shift to send the focused container there |
| Alt+Tab | Return to the previous workspace |
| Alt+Shift+O (letter O) | Move the whole workspace one display right, wrapping at the end |
| Alt+Shift+K+S | Swap Caps Lock and Escape or undo the swap |

**Alt+Shift+0** (zero) sends a container to workspace 10.

In the project picker, **Enter** opens, focuses or reattaches. **Ctrl+S**
adds a Fish shell to an existing session or opens the first shell in a new
one. **Ctrl+E** opens Neovim in a new tmux window and **Escape** cancels.
See [project sessions](development.md#project-sessions) for discovery, session
reuse and project environments.

Tiled Alacritty windows use the theme's transparency. Floating, fullscreen
and visible scratchpad terminals and the project picker are opaque.

## Screenshots and colors

| Keys | Result |
| --- | --- |
| Print | Select a region and copy it to the clipboard |
| Shift+Print | Select a region and annotate in Satty. Enter saves and closes. Copy sends the result to the clipboard instead |
| Alt+Print | Save the focused output only, leaving the clipboard alone |
| Alt+Shift+P+A / Alt+Shift+P+R | Save the whole panorama / a selected region |
| Alt+Shift+P+C | Copy a color as lowercase plain text `#rrggbb` |

Saved PNGs go to the **persisted** `~/pictures/YYYY-MM-DD_HH-MM-SS.png`
with `-1`, `-2`, etc. added before the extension on collision. Escape cancels
selection or annotation. Canceled and invalid selections leave the clipboard
alone and create no screenshot.

## Clipboard history

History starts off. Open **Clipboard** just before Notifications and choose
**Start clipboard history** to collect new text and image copies. The slash
disappears from the icon on every display while recording. **Alt+V** or
**Open history** searches the list. Enter copies the selected original back
to the clipboard and Escape cancels. Opening the picker never starts recording
or imports the previous clipboard.

**Stop recording before copying secrets.** Passwords, client data and
screenshots can appear in history. The watcher skips the KDE password-manager
hint, including `wl-copy --sensitive`, but applications can omit the hint.
The primary selection and Whonix guest clipboards are outside this workflow.

- **Clear history and keep recording** erases the list and collects new copies.
- **Stop and erase clipboard history** disables recording and removes its
  private runtime directory. Manual, idle and pre-sleep locking, Sway exit
  and session termination also stop recording and erase history. Unlock
  leaves history off.
- Clearing and stopping preserve the current clipboard. A secret can still
  be pasted while its owner is serving it.

`drew-clipboard.service` keeps up to 100 distinct entries and 64 MiB of
content and previews in `$XDG_RUNTIME_DIR/drew-clipboard`. It skips items over
16 MiB and images over 32 megapixels. Search covers the first 512 characters
of UTF-8 text and the format and dimensions of PNG, JPEG, GIF and WebP images.
Previews use the first frame. Wofi's normal cache is disabled.

## Displays and workspaces

Kanshi automatically selects a profile. From left to right, **desk** uses
the laptop, center LG and right LG. **hdmi** uses the laptop and center LG,
**displayport** the laptop and right LG, and **mobile** the laptop alone.
A single external sits immediately beside the laptop with the matching
panorama crop.

| Preferred display | Resolution | Workspaces |
| --- | --- | --- |
| Laptop | 1920×1200 | 1, 4, 7, 10 |
| Center LG | 1920×1080 | 2, 5, 8 |
| Right LG | 1920×1080 | 3, 6, 9 |

Missing displays' workspaces fall back to the laptop and return on reconnect.
An explicit workspace move changes that workspace's preference for its
lifetime. Use **Alt+Shift+O** to move it back.

If placement looks wrong, inspect the profile and actual geometry first.
These read-only commands omit monitor identities.

```fish
kanshictl status
swaymsg -rt get_outputs | jq '.[] | {name,active,rect}'
swaymsg -rt get_workspaces | jq '.[] | {num,output}'
```

An unexpected set of displays can yield `(none)`. Check the connected displays
against the [layout](../hosts/x1c-g9/displays.nix). Connector names can
change. The [profiles](../hosts/x1c-g9/display-profiles.nix) distinguish the
two LGs using sops-nix secrets rendered at runtime. Keep serials out of
source, the Nix store and reports. Never share raw output dumps or templates.

## AGS controls and audio

Each bar has workspace buttons on the left and controls on the right.
Popups follow their buttons and shift left at the screen edge. The order is
Tray (when populated), Clipboard, Notifications, Presentation, Tailscale,
Network, Microphone, Speaker, Bluetooth, Display, Performance, Session, Power
and Clock. Hover over a control for its name and status or available actions.

- Open Tray for application icons and right-click an item for its menu.
- The analog clock updates each minute. Hover for the exact 24-hour time and
  date. Click for local time with seconds, the time zone and UTC offset,
  today's date, the ISO week number and a browsable calendar.
- Network shows link and Wi-Fi status and can scan. Bluetooth lists connected
  devices. Tailscale can connect or disconnect the workstation.
- Microphone and Speaker independently select defaults, adjust levels and
  mute. Hover for full device names. Hardware mute keys follow the default
  input and output. The mute LEDs reflect their state. Volume keys step
  by 5% up to 100%. Playback keys use
  `playerctl` when available.
- **Alt+Shift+B+C** connects AirPods and selects their output.
  **Alt+Shift+B+D** disconnects them. If the fallback is wrong, reselect
  Speaker. For Meet, see [OBS virtual devices](obs-virtual-devices.md).
- Display adjusts laptop brightness and toggles Gammastep. Brightness keys
  step by 5% and the down key stops at 5%. Check **Running** or **Stopped**
  because the scheduled color temperature can appear even when stopped.
- Performance shows resource use, temperatures, storage, failed services
  and kernel reboot status. Power shows battery health and policy. See
  [maintenance](maintenance.md#diagnose-a-problem) for diagnostics.

## Locking, notifications and presentation

**Alt+Shift+S+L** or **Session → Lock** locks immediately, as does the
pre-sleep hook. Normally Sway requests a lock after five idle minutes with
two seconds of grace and turns displays off after ten idle minutes.

**Session → Keep awake** blocks idle and sleep indefinitely until disabled.
**Presentation** takes its own inhibitor, pauses automatic locking, display
blanking and Gammastep, and suppresses Mako banners. Manual lock still works.
Disabling presentation restores Gammastep only if previously running and
leaves Keep Awake and manual Do Not Disturb alone.

[Mako banners](../home/drew/themes/mako.conf.in) stack downward from the top
left, below the workspace buttons on the focused display. Mako shows up
to two banners and a count of any others. Unless an application specifies
a timeout, ordinary banners expire after six seconds and critical ones
stay until dismissed.

Right-click a banner to dismiss it. **Notifications** can dismiss all,
restore the last notification or toggle manual Do Not Disturb
(`do-not-disturb`). Both banners and the count stay hidden while either
that mode or `drew-presentation` is active.

If the Presentation popup says **Protection incomplete**, stop sharing
before troubleshooting and disable presentation. If it says **Recovery
needed**, choose **Recover presentation mode** or run `presentation-mode recover`.
This retries outstanding restoration and clears the presentation service's
failed state on success. Leave the markers in `$XDG_RUNTIME_DIR/drew-presentation`
in place for recovery. Check service states without reading notifications
with these read-only commands. The inhibitor units can be inactive or absent
when their controls are off.

```fish
systemctl --user is-active drew-presentation.service drew-ags-keep-awake.service
systemctl --user is-active gammastep.service mako.service
```

**Session interruption.** Session asks for confirmation before reboot or
shutdown. **Alt+Shift+S+R** requests reboot and **Alt+Shift+S+X** requests
poweroff directly, bypassing the popup confirmation.

## PaperColor themes

Set [theme-variant.nix](../home/drew/theme-variant.nix) to `"light"` or
`"dark"` and follow the [build and activation procedure](maintenance.md#compare-and-activate).
Home Manager [fingerprints](../home/drew/modules/desktop/theme.nix) GTK,
Sway, tmux, Mako and AGS separately. On graphical activation it updates
changed environment settings, reloads affected configuration and restarts
AGS only when its fingerprint changes. A missing session bus or failed
[refresh](../home/drew/scripts/refresh-theme.sh) leaves a retry for the next
activation. **Alt+Shift+C+R** reloads live Sway, including display handling.

## Firefox Personal and Work

Firefox owns the profile group, names and directories. The Work profile can
belong to the group without a separate entry in `profiles.ini`. Store just the
two directory basenames in `firefox-personal-directory` and
`firefox-work-directory` in the [encrypted workstation file](../secrets/README.md).
Use distinct names, preserving spaces. Keep these names out of Git and logs.

Home Manager generates [two preference files](../home/drew/modules/firefox.nix)
and [links each one](../home/drew/scripts/firefox-profiles.py) as `user.js` in
the corresponding existing directory under `~/.mozilla/firefox/`. Firefox applies
them at startup. Personal uses HTTPS-only mode and prompts for download locations.
Work sanitizes on shutdown and hides sponsored content.

Activation checks both destinations before retiring the old Home Manager links.
It rejects symlinked directories and unmanaged `user.js` files. Preserve any
conflicting file separately before retrying. Missing profiles are skipped. After
creating or restoring one in Firefox, activate again and restart Firefox.
The links point directly into the Home Manager generation so rolling back can
restore the previous links. Before changing a mapping, close Firefox and remove
only the obsolete managed link from the former directory.

Both follow the theme and preserve cookies and site storage on shutdown.
Bookmarks, history, credentials and sessions remain mutable in persisted
`~/.mozilla`, outside Git. If a profile appears empty, first check its
registration and the persistence mount. If restoration is necessary, close
Firefox and preserve the existing data before restoring the matching profile
and registration together. Generating `user.js` alone cannot recreate these.
Keep the two profiles separate and never replace one with the other.
