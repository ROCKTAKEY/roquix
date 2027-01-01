#!/bin/sh
# Run without reconfiguring Home or exposing host devices and D-Bus sockets.
set -eu
root=$(cd "$(dirname "$0")/.." && pwd)
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT

for session in wayland x11; do
    cat > "$dir/home.scm" <<SCM
(use-modules (gnu home) (gnu services) (gnu home services desktop)
             (roquix home services udiskie))
(home-environment
 (services
  (list (service home-dbus-service-type)
        (service home-udiskie-service-type
                 (home-udiskie-configuration (session '$session))))))
SCM
    home=$(guix home build -L "$root/channel" "$dir/home.scm")
    set --
    closure=$(guix gc --requisites "$home")
    for item in $closure; do
        set -- "$@" --expose="$item"
    done
    guix shell --container --no-cwd --user=tester "$@" \
        bash coreutils sway xorg-server dbus python python-dbusmock python-dbus python-pygobject -- \
        python3 - "$home" "$session" < "$root/tests/udiskie-home-integration.py"
done
