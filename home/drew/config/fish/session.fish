if status is-login; and test (tty) = /dev/tty1; and test -z "$WAYLAND_DISPLAY"; and test -z "$DISPLAY"
    # PAM normally starts the user bus before tty1. Wait only during a slow
    # startup and check shutdown jobs again before handing the tty to Sway.
    for attempt in (seq 1 50)
        set -l jobs (systemctl list-jobs --no-legend)
        or break
        if string match -qr '(^|[[:space:]])(shutdown|poweroff|reboot|halt|kexec)\.target[[:space:]]+start([[:space:]]|$)' -- $jobs
            break
        end
        if test -S "$XDG_RUNTIME_DIR/bus"; and systemctl --user is-active --quiet dbus.socket
            exec systemd-cat -t sway sway
        end
        sleep 0.1
    end
else if test -z "$TMUX"
    tmux new-session -A -s default
end
