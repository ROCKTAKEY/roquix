---
name: update-roquix-strata
description: Update roquix's Strata (strata-hip) Guix package to a requested or latest stable release, including scheduled updates, HIP patches, release assertions, and build verification.
---

# Update Roquix Strata

## Identify the release and affected files

Read `channel/roquix/packages/strata.scm` and record the current version and
`%strata-commit` before editing. If the release URL is blank, use the
[latest stable Strata release](https://github.com/Niko1221/Strata/releases/latest).
Resolve the selected tag to its full commit SHA, peeling annotated tags.
Strip the leading `v` for the package version.

Search from the repository root before editing. Set `old_version` and
`old_commit` to the recorded values.

```sh
rg -n -F -e "$old_version" -e "$old_commit" --hidden -g '!.git' .
rg -il 'strata' tests
rg --files channel/roquix/packages/strata
```

Review matches in context. Preserve historical patch references and unrelated
packages that happen to share a version.

## Update the package, test, and documentation together

1. Hash the exact archive used by the origin with `guix hash` after downloading
   `https://codeload.github.com/Niko1221/Strata/tar.gz/<full-commit>`.
   Update `%strata-commit`, `version`, and the origin's base32 SHA-256.
2. Set the literal expected release in `tests/strata-package.scm` from the
   selected tag. Keep it independent of the evaluated package version.
3. Update the release in `channel/roquix/packages/strata/README.org`.
   Read the engine version separately from the upstream
   `project(strata VERSION ...)` declaration in `engine/CMakeLists.txt`.
4. Inspect upstream changes against the HIP setup, engine targets, server
   tests, and origin snippet. Verify the patches in declaration order with
   `guix build -L channel --source strata-hip`. Adapt affected patches and
   check the resulting source. Follow `build-guix-packages` for dependency,
   license, outbound communication, and build log checks.

## Verify before reporting completion

Run the repository test even when the version already matches or a full
build is blocked. Use script mode so the shell receives the test exit status.

```sh
guix repl -L channel -- tests/strata-package.scm
git diff --check
```

Run any other affected repository tests found above. Repeat the old-version
search and inspect the final diff for stale release references.

```sh
guix build -L channel strata-hip --max-jobs=1 --cores=4 > /tmp/guix-build-strata-hip.log 2>&1
```

Keep the package check phase enabled. It runs CPU, server, and setup tests,
including the local `test_setup.py`. Derivation generation alone skips them.
On a compatible GPU host, check the installed tools without downloading models.

```sh
guix shell -L channel strata-hip -- strata-device --selftest
guix shell -L channel strata-hip -- strata-setup --check
```

Report the selected release and commit, repository test result, build result,
and GPU checks. Identify any blocked verification and its cause. When
committing the update, use `strata-hip: Update to VERSION.`.
