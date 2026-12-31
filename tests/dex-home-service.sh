#!/bin/sh
# Run from the repository root with sh tests/dex-home-service.sh.
set -eu

base=$(guix home build -L channel examples/dex-home-minimal.scm)
managed=$(guix home build -L channel examples/dex-home.scm)
sway=$(guix build sway)
dbus=$(guix build dbus | grep -v -- '-doc$')
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for build in "$base" "$managed"; do
    home=$(mktemp -d "$tmp/session.XXXXXX")
    mkdir -p "$home/.config/autostart" "$home/run" "$home/xdg"
    chmod 700 "$home/run"
    echo 'xwayland disable' > "$home/config"
    ln -s "$build/files/.config/shepherd/init.scm" "$home/init.scm"
    cat > "$home/.config/autostart/probe.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Probe
OnlyShowIn=sway;
Exec=$home/probe
DESKTOP
    cat > "$home/probe" <<'PROBE'
#!/bin/sh
set -eu
case "$WAYLAND_DISPLAY" in
    /*) socket=$WAYLAND_DISPLAY ;;
    *)  socket=$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY ;;
esac
test -S "$socket"
echo "$WAYLAND_DISPLAY $XDG_CURRENT_DESKTOP" > "$HOME/observed"
echo "$DBUS_SESSION_BUS_ADDRESS" >> "$HOME/runs"
PROBE
    # Observe the activation environment on the private bus as well.
    mkdir -p "$home/data/dbus-1/services"
    cat > "$home/data/dbus-1/services/org.example.Probe.service" <<SERVICE
[D-BUS Service]
Name=org.example.Probe
Exec=$home/activated
SERVICE
    cat > "$home/activated" <<'ACTIVATED'
#!/bin/sh
echo "$WAYLAND_DISPLAY $XDG_CURRENT_DESKTOP" > "$HOME/activation"
ACTIVATED
    chmod +x "$home/probe" "$home/activated"

    # Model a GDM login with an existing bus and a Home-managed bus
    # with no desktop name in Shepherd, respectively.
    if test "$build" = "$base"; then
        # dex continues after a missing executable, then exits with status 1.
        cat > "$home/.config/autostart/broken.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Broken
Exec=$home/missing
DESKTOP
        set -- env XDG_CURRENT_DESKTOP=sway:wlroots dbus-run-session --
    else
        set -- env DBUS_SESSION_BUS_ADDRESS="unix:path=$home/run/bus"
    fi
    env -i HOME="$home" PATH="$build/profile/bin:$sway/bin:$dbus/bin:$PATH" \
        XDG_DATA_HOME="$home/data" XDG_RUNTIME_DIR="$home/run" XDG_CONFIG_DIRS="$home/xdg" \
        WLR_BACKENDS=headless WLR_RENDERER=pixman \
        timeout 25 "$@" sh -eu <<'SESSION'
cd "$HOME"
start_shepherd() {
    shepherd --silent -c "$HOME/init.scm" -l "$HOME/log"
}
# Exercise both socket discovery and a pre-existing absolute display path.
if test -z "${XDG_CURRENT_DESKTOP:-}"; then start_shepherd; fi
sway -c "$HOME/config" &
pid=$!
cleanup() {
    result=$?
    herd stop root >/dev/null 2>&1 || :
    kill "$pid" 2>/dev/null || :
    if test "$result" -ne 0; then cat "$HOME/log" >&2; fi
}
trap cleanup EXIT
if test -n "${XDG_CURRENT_DESKTOP:-}"; then
    until test -S "$XDG_RUNTIME_DIR/sway-ipc.$(id -u).$pid.sock"; do
        kill -0 "$pid"
        sleep 0.1
    done
    for socket in "$XDG_RUNTIME_DIR"/wayland-*; do
        if test -S "$socket"; then export WAYLAND_DISPLAY="$socket"; break; fi
    done
    test -S "$WAYLAND_DISPLAY"
    start_shepherd
fi
until test -s "$HOME/runs"; do kill -0 "$pid"; sleep 0.1; done
# Ask the bus to start the probe without waiting for a method reply.
dbus-send --session --type=method_call --dest=org.example.Probe / \
    org.freedesktop.DBus.Peer.Ping
until test -s "$HOME/activation"; do sleep 0.1; done
test "$(cat "$HOME/activation")" = "$(cat "$HOME/observed")"
test "$(cut -d ' ' -f2 "$HOME/observed")" = "${XDG_CURRENT_DESKTOP:-sway}"
export SWAYSOCK="$XDG_RUNTIME_DIR/sway-ipc.$(id -u).$pid.sock"
swaymsg reload
herd load root "$HOME/init.scm"
herd start dex
sleep 1
test "$(cat "$HOME/runs")" = "$DBUS_SESSION_BUS_ADDRESS"
if test -f "$HOME/.config/autostart/broken.desktop"; then
    grep -Fq "broken.desktop" "$HOME/log"
fi
SESSION
done
