#!/bin/sh
# Run with a profile containing the checkout's Guix extensions.
set -eu
profile=$(CDPATH='' cd -- "${1:?Usage: prune-registry-inputs.sh GUIX_PROFILE}" && pwd)
guix="$profile/bin/guix"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT HUP INT TERM
export HOME="$root/home" XDG_CACHE_HOME="$root/cache" GUILE_AUTO_COMPILE=0
unset GUILE_LOAD_PATH GUILE_LOAD_COMPILED_PATH GUIX_PACKAGE_PATH GUIX_EXTENSIONS_PATH GUIX_PROFILE
GUIX_EXTENSIONS_PATH=$("$profile/bin/guix" shell guix-prune-registry-inputs -- printenv GUIX_EXTENSIONS_PATH)
export GUIX_EXTENSIONS_PATH
cd "$root"
dir=channel/roquix/packages
mkdir -p "$HOME" "$dir/bun-bootstrap"
prune() { "$guix" prune-registry-inputs "$@"; }
reject() {
    if prune "$@" >out 2>err; then
        echo "Unexpected success: $*" >&2
        exit 1
    fi
}
prune --help | grep -q -- --dry-run
reject
npm=$dir/npm-origins.scm
rust=$dir/rust-crates.scm
cat >"$npm" <<'SCM'
(define-public npm-x@1 (npm-archive "x" "1" "a"))
(define-public npm-x@2 (npm-archive "x" "2" "b"))
(define-public npm-x@3 (npm-archive "x" "3" "c"))
SCM
echo '(define-node-inputs lookup (app => (list npm-x@1)))' >"$dir/node-packages.scm"
echo '(define-bun-lock-inputs lookup (bun => (list npm-x@2)))' >"$dir/bun-bootstrap/lock-inputs.scm"
cat >"$rust" <<'SCM'
(define rust-y (crate-source "y" "1" "a"))
(define rust-z (crate-source "z" "2" "b"))
(define-cargo-inputs lookup (app => (list rust-y)))
SCM
sha256sum "$npm" "$rust" >before
reject --ecosystem typo
reject --unknown
reject unexpected
prune --dry-run >preview
printf 'unused npm x 3\nunused crates.io z 2\n' >expected
test "$(cat preview)" = "$(cat expected)"
sha256sum -c before
mv "$dir/node-packages.scm" node
reject
mv node "$dir/node-packages.scm"
mv "$rust" cargo
echo '(define rust-y (crate-source "y" "1" "a"))' >"$rust"
reject
mv cargo "$rust"
sha256sum -c before
cp "$npm" npm
cp "$rust" rust
prune --ecosystem npm >out
test "$(cat out)" = "removed npm x 3"
test "$(cat "$rust")" = "$(cat rust)"
test "$(grep -c npm-archive "$npm")" = 2
prune --ecosystem=crates.io >out
test "$(cat out)" = "removed crates.io z 2"
test "$(grep -c crate-source "$rust")" = 1
sha256sum "$npm" "$rust" >after
cp npm "$npm"
cp rust "$rust"
prune >out
test "$(cat out)" = "$(sed 's/^unused/removed/' expected)"
sha256sum -c after
prune >out
test ! -s out
sha256sum -c after
