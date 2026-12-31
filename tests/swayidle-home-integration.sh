#!/bin/sh
# Run as an ordinary user with Guix, without reconfiguring the user's Home.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cat > "$dir/home.scm" <<'SCM'
(use-modules (gnu home) (gnu services) (roquix home services swayidle))
(home-environment
 (services
  (list
   (service home-swayidle-service-type
            (home-swayidle-configuration
             (wait? #t)
             (timeouts
              (list (swayidle-timeout
                     (seconds 1)
                     (command "echo $WAYLAND_DISPLAY >> $HOME/events")
                     (resume "echo resumed >> $HOME/events")))))))))
SCM

home=$(guix home build -L "$root/channel" "$dir/home.scm")

# The Home contains symlinks to other store items.  Expose its entire
# closure read-only, without sharing the checkout or the Guix daemon.
set --
closure=$(guix gc --requisites "$home")
for item in $closure; do
    set -- "$@" --expose="$item"
done
guix shell --container --no-cwd --user=tester "$@" bash coreutils sway -- \
    sh -eu -s -- "$home" <<'CONTAINER'
home=$1
dir=$(mktemp -d)
test ! -e /run/dbus/system_bus_socket
runtime=/run/user/$(id -u)
test ! -e "$runtime/bus"
for socket in "$runtime"/wayland-*; do
    test ! -S "$socket"
done
test ! -e /var/guix/daemon-socket/socket
cleanup() {
    status=$?
    if test -S "$dir/socket"; then
        herd stop root || :
    fi
    if test -n "${sway_pid:-}"; then
        kill "$sway_pid" 2>/dev/null || :
        wait "$sway_pid" || :
    fi
    if test "$status" -ne 0; then
        cat "$dir"/*.log "$dir"/state/*/*.log 2>/dev/null || :
    fi
    rm -rf "$dir"
}
trap cleanup EXIT
herd() {
    "$home/profile/bin/herd" -s "$dir/socket" "$@"
}

export HOME="$dir" XDG_RUNTIME_DIR="$dir" XDG_STATE_HOME="$dir/state"
export XDG_CONFIG_HOME="$dir/config" XDG_CACHE_HOME="$dir/cache"
export XDG_DATA_HOME="$dir/data" LC_ALL=C
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET SWAYSOCK DBUS_SESSION_BUS_ADDRESS
mkdir -p "$XDG_STATE_HOME" "$XDG_CONFIG_HOME"
echo 'xwayland disable' > "$dir/sway.conf"
WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
    sway -c "$dir/sway.conf" > "$dir/sway.log" 2>&1 &
sway_pid=$!

"$home/profile/bin/shepherd" -s "$dir/socket" -l "$dir/shepherd.log" \
    -c "$home/files/.config/shepherd/init.scm"

wait_for_events() {
    for attempt in $(seq 1 100); do
        if test -f "$dir/events" && test "$(wc -l < "$dir/events")" -eq "$1"; then
            return
        fi
        sleep 0.1
    done
    echo "Expected $1 swayidle events" >&2
    return 1
}

# Rosenthal must discover the private compositor and publish its display.
wait_for_events 1
display=$(cat "$dir/events")
test -S "$dir/$display"
# On SIGTERM swayidle runs pending resume commands.
herd stop swayidle
wait_for_events 2
herd start swayidle
wait_for_events 3
# Stopping the session must also stop its dependent swayidle process.
herd stop graphical-session
wait_for_events 4
expected=$(printf '%s\n' "$display" resumed "$display" resumed)
test "$(cat "$dir/events")" = "$expected"
CONTAINER
