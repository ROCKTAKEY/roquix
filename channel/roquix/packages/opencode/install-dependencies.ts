// Bun 1.3 compares the full patch and trust lists. The 1.4 lock records
// only entries present in the resolved graph. Use those lists during install.
const manifestPath = "package.json"
const pluginPath = "packages/plugin/package.json"
const paths = [manifestPath, pluginPath, "bun.lock"]
const originals = await Promise.all(paths.map(path => Bun.file(path).text()))
const manifest = JSON.parse(originals[0])
const plugin = JSON.parse(originals[1])
const lock = Bun.JSONC.parse(originals[2])
manifest.patchedDependencies = lock.patchedDependencies
manifest.trustedDependencies = lock.trustedDependencies

// Bun 1.3 treats the identical optional peer and dev workspace dependency
// as a lockfile change. The dev dependency still installs this workspace.
const theme = "@opencode/theme"
const lockedPlugin = lock.workspaces["packages/plugin"]
delete plugin.peerDependencies[theme]
delete plugin.peerDependenciesMeta[theme]
delete lockedPlugin.peerDependencies[theme]
lockedPlugin.optionalPeers = lockedPlugin.optionalPeers.filter(name => name !== theme)

try {
  for (const [index, value] of [manifest, plugin, lock].entries())
    await Bun.write(paths[index], JSON.stringify(value))
  const child = Bun.spawnSync([process.execPath, ...process.argv.slice(2)], {
    stdin: "inherit", stdout: "inherit", stderr: "inherit",
  })
  process.exitCode = child.exitCode
} finally {
  for (const [index, path] of paths.entries()) await Bun.write(path, originals[index])
}
