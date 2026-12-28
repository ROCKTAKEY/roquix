#!/bin/sh
# Verify opt-in command discovery against the checkout, without an installed channel.
set -eu
repository=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT HUP INT TERM
guix repl -- "$repository/tests/extra-profile/channel-profile.scm" \
    "$repository" "$root" "$(command -v guix)"

export HOME="$root/home" XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache"
export GUILE_AUTO_COMPILE=0 LC_ALL=C
unset GUILE_LOAD_PATH GUILE_LOAD_COMPILED_PATH GUIX_PACKAGE_PATH GUIX_EXTENSIONS_PATH GUIX_PROFILE
mkdir -p "$HOME"
guix="$root/profile/bin/guix"
commands='import-node-lock import-bun import-pub audit-channel audit-registry-inputs prune-registry-inputs extra-profile'

for command in $commands; do
    if "$guix" "$command" --help > "$root/output" 2>&1; then
        echo "$command was available before installation" >&2
        exit 1
    fi
    grep -q 'command not found' "$root/output"
    # guix edit must open this package, not the shared build helper.
    location=$(EDITOR=echo "$guix" edit "guix-$command")
    line=${location%% *}
    file=${location#* }
    sed -n "${line#+}p" "$file" | grep -Fq '(package'
    sed -n "$((${line#+} + 1))p" "$file" | grep -Fq "(name \"guix-$command\")"

    "$guix" shell "guix-$command" -- "$guix" "$command" --help > "$root/help"
    grep -q "guix $command" "$root/help"
done

# The channel audit uses the registry audit library without registering its CLI.
if "$guix" shell guix-audit-channel -- "$guix" audit-registry-inputs --help > "$root/output" 2>&1; then
    echo 'guix-audit-channel also registered audit-registry-inputs' >&2
    exit 1
fi
grep -q 'command not found' "$root/output"

for test in node-lock-import-cli bun-import-cli pub-import-cli prune-registry-inputs; do
    sh "$repository/tests/$test.sh" "$root/profile"
done
