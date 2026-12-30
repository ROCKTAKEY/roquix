---
name: update-roquix-t3code
description: Update roquix's T3 Code packages and the ROCKTAKEY fork to the same upstream release. Use for t3code updates, fork revision bumps, dependency cache regeneration, and Guix verification of desktop and CLI packages.
---

# Update Roquix T3 Code

## Scope and completion

Every T3 Code update includes both the upstream packages (`t3code`,
`t3code-cli`) and the session-sharing variants (`t3code-rocktakey`,
`t3code-cli-rocktakey`), unless the user explicitly narrows the scope.
Rebase the fork's `main` branch onto the selected upstream release and pin
the resulting commit as part of the same task. An upstream-only version bump with the
variant left on its old base does not complete the update.

The definitions live in `channel/roquix/packages/t3code.scm`. Use
`test-driven-development` for implementation and regression checks,
`build-guix-packages` for build execution and logs, and `verify-guix-pull`
for channel verification.

## Select the release and rebase the fork

1. Confirm the requested release, or the latest stable tag of
   [pingdotgg/t3code](https://github.com/pingdotgg/t3code/releases), from
   upstream. Compare its manifests, `pnpm-lock.yaml`, `pnpm-workspace.yaml`,
   patches, native Cargo locks, Electron version, Ghostty revision, and SPDX
   data version with the currently packaged sources.
2. Maintain the fork's features on [ROCKTAKEY/t3code](https://github.com/ROCKTAKEY/t3code)
   branch `main`. In a dedicated checkout, fetch the fork's `main`, the
   packaged commit, and the upstream release tags. Record the fetched tip
   as `old_tip` before changing anything. Compare it with the packaged
   commit and identify the previous upstream release (`old_base`).
3. Rebase the fork's independent commits onto the selected release. Preserve
   Codex and OpenCode session sharing, optional forced worktree removal, and
   Ollama Cloud usage reporting through OpenCode. Keep these in the fork.

   From the fetched `main` tip, run `git rebase --onto "$release" "$old_base"`.
   Resolve conflicts against the release's interfaces and account for features
   already integrated upstream. Review the changes with
   `git range-diff "$old_base..$old_tip" "$release..HEAD"`. Verify that the
   release is an ancestor of HEAD and `git rev-list --merges "$release"..HEAD`
   is empty. Follow the fork checkout's `AGENTS.md` and run
   `vp run check:changed <release-tag>`.
4. Within the session's publication authorization, publish the rebased tip
   with `git push --force-with-lease=refs/heads/main:"$old_tip" fork HEAD:refs/heads/main`
   where `fork` points to ROCKTAKEY/t3code. If the lease fails, fetch and
   reconcile the new changes before retrying. Verify the published SHA.
5. Pin the full published commit and derive the variant version from its actual
   release base using `git-version`. Download that exact commit's archive and
   compute its hash. Verify that the archive is reachable before declaring
   the package update complete. Report any unresolved publication constraint
   explicitly, together with the local SHA and remaining work.

## Review privacy changes

For every update, compare the packaged and target releases and inspect the
rebased fork for changes to analytics, OpenTelemetry, and credential access.
Trace startup through identity creation and event export. Record which files,
environment variables, and account identifiers each path reads, what it stores,
and which event fields it sends to which destinations.

Check which provider files analytics reads even with no previous login,
including `~/.codex/auth.json` and `~/.claude.json`. Trace how it identifies
the installation when account IDs are absent.

Carry forward `remove-telemetry.patch` and the source deletions in both origins.
Check for new senders, account counting, device IDs, relay traces, and settings
or onboarding controls. Preserve local diagnostics and the usage view.
Keep the launcher overrides `T3CODE_TELEMETRY_ENABLED=false` and
`T3CODE_OTEL_SDK_DISABLED=true` as a fallback. Run the installed
`check-telemetry-exclusion.mjs` check on all four packages. It bypasses the
launchers and requests Full and OTLP export so the overrides cannot hide a
regression. Check that clients see a locked Off status.

Use a temporary home and synthetic credentials for runtime checks. Direct
exports to a local receiver and block external traffic. In the update report,
cite the reviewed revisions and summarize changed behavior, remaining reads,
outbound data, and anything verified only by source inspection. Distinguish
code removed by packaging from features disabled at runtime.

## Source and dependency identities

- Update the release version, release archive hash, fork commit, fork archive
  hash, and variant version together. Hash codeload archives with `guix hash`;
  these origins use `url-fetch`, not a recursive checkout hash.
- Match Electron to the desktop manifest and verify its release archive hash.
  The Electron origin uses `url-fetch/zipbomb`; retain that origin method.
- Import the patched release lock with
  `guix shell guix-import-node-lock -- guix import-node-lock -i channel/roquix/packages/node-packages.scm -f /path/to/pnpm-lock.yaml t3code`.
  Each variant installs the selected workspaces offline in its own build directory.
- Compare the updated fork's workspace manifests, lockfile and patches before
  sharing this dependency group. Give the fork its own group if
  its dependency inputs differ.
- Compare the native helper Cargo locks and native addon versions with
  `rust-crates.scm`. Use `package-rust-for-guix` when native Rust inputs or
  packaging need changes. Preserve source-built addons and the offline
  application build; npm prebuilt native binaries must not bypass them.
- After manual crate imports, run `guix repl -L channel -- scripts/prune-crates.scm`
  and review the removed definitions.
- Match document dependency versions to the source pins in
  `channel/roquix/packages/node-sources.scm` (Office, SQL, PDF.js and its codecs). Shared Emscripten,
  wasm-bindgen, and Rust WASM sysroots live in
  `channel/roquix/packages/wasm.scm`. Betteroffice module settings use the
  validated `wasm-module` constructor. Betteroffice needs its matching
  TypeScript sources and generated wasm-bindgen JavaScript; replacing only
  the WASM can break the binding ABI. Preserve shared source modules and
  worker entry resolution when staging those sources. PDF.js also needs its
  worker rebuilt against the generated codec bindings; the codecs have
  independent derivations. Keep PDF.js's version and commit authoritative for
  its source, dependency cache, and generated worker metadata.
  SQL.js's conditional browser export requires the browser build as well as
  its default entry.
  Keep ordinary dependency staging and Linux icon generation in Scheme phases.
  `(roquix build t3code staging)` handles Office source conversion and
  runtime dependency copying and linking. Keep T3 Code-specific Scheme modules,
  helper scripts, and installed checks together under `packages/t3code/`.
  The small `select-runtime-roots.mjs` script calls
  upstream dependency-selection APIs and returns JSON; keep those policies
  authoritative in upstream rather than duplicating them in Scheme. Preserve
  JSON object order when rewriting conditional exports (`#:ordered #t`).
- Match Playwright's WebP codec to its upstream `utils/libwebp-wasm`
  wrapper and pinned libwebp source. Replace both the WASM and the JavaScript
  glue inlined into `playwright-core/lib/coreBundle.js`; changing only the
  WASM risks an Emscripten binding mismatch. Verify a lossless RGBA round-trip
  through the installed Playwright exports and include the codec in the
  source-built WASM audit.
- Reuse Guix WASM toolchain packages where their versions match. Rust's WASM
  sysroot is a hidden package binding, so an unsuccessful name search does
  not prove its absence. A separately built sysroot must match the compiler;
  verify it by linking a WASM program, including the paired `.rlib` and
  `.rmeta` files used by recent Rust releases. Regenerate changed WASM Cargo
  input groups from the corresponding upstream locks.
- Check source substitutions against the new source, including the packaged
  Chromium preview service and test-toolchain Vite resolution. Keep the Guix
  package version authoritative for application version output because the
  release tag can be newer than workspace manifest versions.

## Verification

Update the release and fork expectations in `tests/t3code-cli-package.scm`.
Run the repository checks:

```sh
guix repl -L channel -- tests/t3code-cli-package.scm
guix repl -L channel -- tests/t3code-home-service.scm
guix repl -L channel -- tests/t3code-wasm-module.scm
guix repl -L channel -- tests/pdfjs-package.scm
node --test tests/t3code-runtime-dependencies.mjs tests/t3code-office-sources.mjs
```

Build all four exact package definitions, retaining build logs:

```sh
guix build -L channel --max-jobs=1 --cores=4 \
  t3code t3code-cli t3code-rocktakey t3code-cli-rocktakey \
  > /tmp/t3code-build.log 2>&1
```

The installed checks in
`channel/roquix/packages/t3code/package-tests/` exercise native
modules, terminal execution, desktop resources, the Web UI, and CLI pairing.
Keep these checks enabled. If an HTTP assertion fails, inspect the selected
source's route definitions and authentication middleware before changing the
expected status. An unknown GET route can return the SPA HTML with status
200; that is not evidence of successful API authentication. The authenticated
POST `/api/auth/websocket-ticket` is suitable for checking unauthenticated
rejection and paired access when present in the selected release. Verify
single-use pairing credentials as well, and keep credentials out of logs.

The installed WASM check compares module hashes with declared source-build
outputs and rejects Windows or macOS executables. Its expected count must
follow the selected release's actual assets. Run staging regressions with the
package's Node version too: these tests exercise upstream selection and Node
resolution through the Scheme staging implementation, including distinct peer
closures, cycles, and read-only Office sources.

Verify both variant-specific functionality and shared runtime contracts.
Run relevant lint and `git diff --check`. Use a temporary-profile `guix pull`
on the final source state, then check package discovery and helper resolution
with the pulled Guix without `-L channel`. Verify the ordinary grafted output,
including its reported version, rather than only an ungrafted derivation.

Commit the validated roquix changes with `t3code: Update to VERSION.`. Report
both the upstream version and the variant's new base and pinned commit, along
with build and pull results. Distinguish repository/package updates from
installation into the user's running environment.
