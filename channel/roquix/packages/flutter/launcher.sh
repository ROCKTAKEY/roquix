#!@bash@
set -eu

export PATH="@path@:$PATH"
export FLUTTER_SUPPRESS_ANALYTICS=true
export DART_SUPPRESS_ANALYTICS=true

# Flutter writes engine stamps and locks inside the SDK.  Keep one writable
# copy per store item and publish it atomically for concurrent invocations.
root=@out@
sdk="${XDG_CACHE_HOME:-$HOME/.cache}/guix-flutter/${root##*/}"
if [ ! -d "$sdk" ]; then
    mkdir -p "${sdk%/*}"
    (
        flock 9
        if [ ! -d "$sdk" ]; then
            tmp=$(mktemp -d "$sdk.XXXXXX")
            trap 'rm -rf "$tmp"' EXIT
            cp -R --preserve=timestamps "$root/lib/flutter/." "$tmp/"
            chmod -R u+w "$tmp"
            mv -T "$tmp" "$sdk"
        fi
    ) 9>"$sdk.lock"
fi

case ${0##*/} in
    dart) exec "$sdk/bin/dart" "$@" ;;
    *)    exec "$sdk/bin/flutter" --no-version-check "$@" ;;
esac
