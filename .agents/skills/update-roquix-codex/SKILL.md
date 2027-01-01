---
name: update-roquix-codex
description: Update roquix's packaged openai/codex release, audit privacy changes, remove unnecessary transmissions and report findings. Use for Codex package bumps, Cargo.lock imports, fixes to scripts/update-codex.sh and release verification.
---

# Update Roquix Codex

## Overview

Use the repository's updater and validate the resulting package and channel.
Keep package-specific implementation reasons beside the relevant definitions
in `channel/roquix/packages/codex.scm`.

## Workflow

1. Record the packaged upstream tag for the privacy comparison.
   Confirm the latest stable tag with the official GitHub releases API, then
   run the updater from the repository root.
   - `bash scripts/update-codex.sh rust-vX.Y.Z`
   - Upstream Codex tags use the `rust-v...` prefix.
2. If `guix import` fails, fix the local updater. The import command is:

   ```sh
   guix import --insert=channel/roquix/packages/rust-crates.scm \
     crate codex \
     --lockfile="$lockfile"
   ```

3. Review the diff.
   - Perform the source audit below on every release, even when the existing
     privacy patch applies cleanly.
   - Expected package files: `channel/roquix/packages/codex.scm` and
     `channel/roquix/packages/rust-crates.scm`.
   - For pinned Git workspaces such as the MCP SDK, also update the hidden
     package in `rust-sources.scm` and its member aliases in `rust-crates.scm`.
     Follow `package-rust-for-guix`: raw workspace origins from the importer
     do not expose member crates to Cargo's offline registry directory.
   - The updater prunes unused registry crates. After a manual import,
     run `guix repl -L channel -- scripts/prune-crates.scm` from the
     repository root. Review the removed definitions for external users.
   - On the final branch, rerun `guix import` with the release's `Cargo.lock`
     and confirm that `rust-crates.scm` stays unchanged. If it changes, keep
     the generated result and repeat the import before building.
   - Confirm that the release version, source tag, source hash, and generated
     crate inputs all refer to the same upstream release.
   - Check `codex-rs/rust-toolchain.toml` and dependency `rust-version`
     requirements against the available Guix compilers. Prefer the pinned
     compiler when available; a toolchain pin alone does not establish the
     minimum supported Rust version. Before adding another toolchain or
     channel dependency, try the packaged compiler and require the full build
     and runtime checks below. Report the compiler version used.
   - Check each source substitution against the new tree, and update package
     comments and upstream source links when its reason changes.
   - When changing the updater, make it update `%codex-release-version` rather
     than replacing the exported package version expression. Accept Scheme
     formatting with the value on a separate line.
   - Run `python3 tests/codex/test-update.py` locally for updater changes.
4. Validate release identity and package resolution.
   - Run `guix repl -L channel -- tests/codex/release.scm X.Y.Z`. The test
     checks both the channel package version and the upstream source tag.
   - `guix build -L channel -e '(@ (roquix packages codex) codex)' -n`
5. Run a full build before closing out the bump.
   - `guix build -K -L channel -e '(@ (roquix packages codex) codex)'`
   - Capture long logs using `build-guix-packages`.
   - Run the resulting `bin/codex --version` and check the upstream version.
   - Set `output` to the resulting store path and run
     `python3 tests/codex/test-privacy.py "$output/bin/codex"`.
     Follow the runtime checks below for paths outside this test.
   - Cargo tests are disabled in this package; distinguish successful builds
     and runtime checks from upstream test-suite coverage.
   - Check daemon startup from a fresh `CODEX_HOME` in a pure environment.
     This verifies that process-management tools come from the package's
     propagated inputs rather than the host PATH.

     ```sh
     guix shell --pure -L channel \
       -e '(@ (roquix packages codex) codex)' bash-minimal coreutils \
       -- sh tests/codex-daemon-package.sh "$output"
     ```

     The script starts the daemon, checks its running status, and stops it.
     Confirm that `managedCodexVersion`, `cliVersion`, and `appServerVersion`
     in the reported JSON all match the requested release.
     Check for a surviving `pid-update-loop` from this temporary `CODEX_HOME`:
     in 0.163.0 it can outlive `daemon stop`. Terminate only the test-owned
     helper and verify that it exits.
6. Validate the channel with `verify-guix-pull`.
   - Use the existing `verify-guix-pull` skill for the temporary-profile
     `guix pull` check. Fix package-cache or pull failures before closing out
     the bump.
7. Include a privacy report in the update summary even when no issues were
   found. List the tags compared, findings and fixes, remaining transmissions
   and their purpose, tests run, and unverified paths or blockers. Cite source
   locations and distinguish observed traffic from conclusions based on code.
   Flag unresolved risks explicitly and mark incomplete audits as such.

## Privacy audit

Compare the previous and target upstream sources, including changed dependencies
and bundled helpers. Trace sensitive data from collection to storage and
transmission. Check destinations, payloads, triggers, defaults, authentication
and opt-out behavior. Review model input, provider metadata, analytics, metrics,
crash reporting, MCP and hooks separately. A local model can run alongside a
ChatGPT login, and metadata may travel in both headers and request bodies.

Remove unnecessary collection, persistence and disclosure in the package.
Maintain `channel/roquix/packages/codex/privacy.patch` so built-in analytics
and metrics stay disabled even with explicit opt-in, and Responses metadata
omits workspace Git data and persistent installation IDs. Preserve model-visible
working context, authentication and conversation continuity. Check the purpose
of new fields before removing them and document any functional tradeoffs.

The local privacy test checks two HTTP turns through app-server with synthetic
credentials. For new findings, reproduce the leak with synthetic markers and
local receivers, add a regression case and verify the fix on the built binary.
Exercise affected transports and triggers such as WebSocket, MCP, CLI startup,
or explicit analytics overrides. Never use real secrets or private worktrees as
test fixtures. Report any coverage gaps.

## Notes

- `guix show codex` may resolve to the official Guix package instead of
  `(roquix packages codex)`. Prefer `guix build -e '(@ (roquix packages codex)
  codex)'` or module-local checks.
