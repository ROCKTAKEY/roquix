// Prepare resolver metadata from the archives selected by Guix. Package bodies
// stay in the store; every dist.tarball points directly at its local input.
const fs = require('node:fs/promises')
const path = require('node:path')
const { createHash } = require('node:crypto')
const { createReadStream } = require('node:fs')
const { createRequire } = require('node:module')
const { execFileSync } = require('node:child_process')
const [npmRoot, kind, ...manager] = process.argv.slice(2)
const fromNpm = createRequire(path.join(npmRoot, 'package.json'))
const tar = fromNpm('tar')
const semver = fromNpm('semver')
const registry = 'https://registry.npmjs.org/'

// Unpacked sources can contain read-only store files or symlinks to them.
// Replace the workspace entry without opening its original target for writing.
async function replaceWorkspaceFile(file, contents, yamlEncoder) {
  const dir = await fs.mkdtemp(path.join(path.dirname(file), '.guix-node-'))
  try {
    const replacement = path.join(dir, 'replacement')
    await fs.writeFile(replacement, contents)
    if (yamlEncoder) {
      // Peer snapshot IDs can exceed YAML's 1024-character implicit key limit.
      execFileSync(yamlEncoder, ['-p=json', '-o=yaml', '-i', '.. style=""', replacement])
    }
    await fs.rename(replacement, file)
  } finally {
    await fs.rm(dir, { recursive: true, force: true })
  }
}

async function manifest(archive) {
  let chunks
  await tar.t({ file: archive, onReadEntry(entry) {
    if (/^[^/]+\/package\.json$/.test(entry.path)) {
      chunks = []
      entry.on('data', chunk => chunks.push(chunk))
    }
  } })
  if (!chunks) throw new Error('Missing package.json in ' + archive)
  return JSON.parse(Buffer.concat(chunks).toString().replace(/^\uFEFF/, ''))
}

function replaceGitDependencies(pkg, git) {
  let changed = false
  for (const field of ['dependencies', 'devDependencies', 'optionalDependencies']) {
    for (const [name, spec] of Object.entries(pkg[field] || {})) {
      if (git.has(spec)) {
        pkg[field][name] = git.get(spec)
        changed = true
      }
    }
  }
  return changed
}

async function patchWorkspace(dir, git) {
  for (const entry of await fs.readdir(dir, { withFileTypes: true })) {
    const file = path.join(dir, entry.name)
    if (entry.isDirectory() && !['node_modules', '.git'].includes(entry.name))
      await patchWorkspace(file, git)
    if (entry.isFile() && entry.name === 'package.json') {
      const text = await fs.readFile(file, 'utf8')
      if (![...git.keys()].some(spec => text.includes(spec))) continue
      const pkg = JSON.parse(text)
      if (replaceGitDependencies(pkg, git)) await replaceWorkspaceFile(file, JSON.stringify(pkg))
    }
  }
}

// Yarn Classic pins the fetcher in each stanza's resolved field. Keep the
// selectors and dependency graph, and authenticate the actual Guix archive.
async function prepareYarn(lock, entries) {
  const archives = new Map(entries)
  const git = new Map()
  const blocks = (await fs.readFile(lock, 'utf8')).split(/\n(?=[^\s#])/)
  if (!blocks[0].split(/\r?\n/).includes('# yarn lockfile v1'))
    throw new Error('Expected a Yarn Classic v1 lockfile')
  for (let i = 0; i < blocks.length; i++) {
    const block = blocks[i]
    const match = /^  resolved (.+)$/m.exec(block)
    if (!match) continue
    const resolved = match[1].startsWith('"') ? JSON.parse(match[1]) : match[1]
    if (!/^(https?:|git\+)/.test(resolved)) continue
    const url = new URL(resolved)
    if (url.hostname === 'registry.yarnpkg.com') url.hostname = 'registry.npmjs.org'
    const github = url.hostname === 'github.com' && /^\/[^/]+\/[^/]+$/.test(url.pathname) && /^#[a-f0-9]{40}$/.test(url.hash)
    const key = github
      ? 'git+ssh://git@github.com' + url.pathname.replace(/(?:\.git)?$/, '.git') + url.hash
      : url.href.split('#')[0]
    const archive = archives.get(key)
    if (!archive) continue // A group may select a subset of the lock.
    if (key.startsWith('git+ssh:')) {
      // Yarn selects GitFetcher from the requested range, even if the
      // resolved field points to a local tarball. Update the selectors too.
      const header = block.slice(0, block.indexOf('\n')).trimEnd().slice(0, -1)
      const selectors = header.match(/"(?:[^"\\]|\\.)*"|[^,\s]+/g)
      const tarball = 'https://codeload.github.com' + url.pathname.replace(/\.git$/, '') + '/tar.gz/' + url.hash.slice(1)
      const names = selectors.map(token => {
        const selector = token.startsWith('"') ? JSON.parse(token) : token
        const at = selector.indexOf('@', 1)
        if (at < 1) throw new Error('Invalid Yarn selector: ' + selector)
        const range = selector.slice(at + 1)
        if (git.has(range) && git.get(range) !== tarball)
          throw new Error('Conflicting Git resolutions: ' + range)
        git.set(range, tarball)
        return JSON.stringify(selector.slice(0, at + 1) + tarball)
      })
      blocks[i] = [...new Set(names)].join(', ') + ':' + block.slice(block.indexOf('\n'))
    }
    const digest = createHash('sha512')
    for await (const chunk of createReadStream(archive)) digest.update(chunk)
    blocks[i] = blocks[i].replace(/^  integrity .*\n?/m, '').replace(match[0],
      '  resolved ' + JSON.stringify('file:' + archive) + '\n  integrity sha512-' + digest.digest('base64'))
  }
  if (git.size) {
    await patchWorkspace('.', git)
    for (let i = 0; i < blocks.length; i++) {
      blocks[i] = blocks[i].replace(/^(    .+? )(.+)$/gm, (line, name, value) => {
        const spec = value.startsWith('"') ? JSON.parse(value) : value
        return git.has(spec) ? name + JSON.stringify(git.get(spec)) : line
      })
    }
  }
  await replaceWorkspaceFile(lock, blocks.join('\n'))
}

async function main() {
  let input = ''
  for await (const chunk of process.stdin) input += chunk
  const { entries, lock, pnpmLock, yq, install, omitDev, roots = [] } = JSON.parse(input)
  if (kind === 'yarn') return prepareYarn(lock, entries)
  const lockedTags = Object.create(null)
  if (kind === 'npm' && lock) {
    const doc = JSON.parse(await fs.readFile(lock, 'utf8'))
    const sources = new Map(entries)
    const git = new Map()
    for (const [url, archive] of sources) {
      const pin = /^git\+ssh:\/\/git@github\.com\/(.+)\.git#(.+)$/.exec(url)
      if (pin) {
        const shorthand = pin[1] + '#' + pin[2]
        for (const spec of [url, shorthand, 'github:' + shorthand])
          git.set(spec, 'file:' + archive)
      }
    }
    if (git.size) {
      await patchWorkspace('.', git)
      for (const pkg of Object.values(doc.packages || {})) replaceGitDependencies(pkg, git)
    }
    const digests = new Map()
    async function rewrite(records, legacy) {
      for (const record of Object.values(records || {})) {
        const archive = sources.get(record.resolved)
        if (archive) {
          if (!digests.has(archive)) {
            const hash = createHash('sha512')
            for await (const data of createReadStream(archive)) hash.update(data)
            digests.set(archive, 'sha512-' + hash.digest('base64'))
          }
          record.resolved = 'file:' + archive
          record.integrity = digests.get(archive)
        } else if (record.resolved && !record.link && !(omitDev && record.dev) &&
                   /^(?:https?:|git\+)/.test(record.resolved)) {
          throw new Error('Missing locked archive: ' + record.resolved)
        }
        if (legacy) await rewrite(record.dependencies, true)
      }
    }
    let locations = doc.packages
    if (doc.lockfileVersion === 1) {
      locations = Object.create(null)
      locations[''] = JSON.parse(await fs.readFile('package.json', 'utf8'))
      function indexDependencies(parent, records) {
        for (const [name, record] of Object.entries(records || {})) {
          const location = path.posix.join(parent, 'node_modules', name)
          locations[location] = {version: record.version, dependencies: record.requires}
          indexDependencies(location, record.dependencies)
        }
      }
      indexDependencies('', doc.dependencies)
    }
    for (const [location, pkg] of Object.entries(locations || {})) {
      for (const field of ['dependencies', 'devDependencies', 'optionalDependencies']) {
        for (const [name, spec] of Object.entries(pkg[field] || {})) {
          if (!/^[a-z][a-z0-9._-]*$/i.test(spec)) continue
          let dir = location
          for (;;) {
            const target = locations[path.posix.join(dir, 'node_modules', name)]
            if (target) {
              const tags = lockedTags[name] ||= Object.create(null)
              if (tags[spec] && tags[spec] !== target.version)
                throw new Error('Conflicting locked tag: ' + name + '@' + spec)
              tags[spec] = target.version
              break
            }
            if (!dir || dir === '.') break
            dir = path.posix.dirname(dir)
          }
        }
      }
    }
    await rewrite(doc.packages, false)
    await rewrite(doc.dependencies, true)
    await replaceWorkspaceFile(lock, JSON.stringify(doc))
    // npm also consults registry manifests to reconcile workspace overrides.
    const root = JSON.parse(await fs.readFile('package.json', 'utf8'))
    if (!Object.keys(lockedTags).length && !(root.workspaces && root.overrides)) return
  }
  if (kind === 'pnpm' && lock) {
    if (!pnpmLock) throw new Error('No workspace lock in ' + lock)
    const sources = new Map(entries)
    const ids = new Map()
    const records = {}
    for (const [id, record] of Object.entries(pnpmLock.packages || {})) {
      const at = id.lastIndexOf('@')
      const name = record.name || id.slice(0, at)
      const version = record.version || id.slice(at + 1)
      const url = record.resolution.tarball ||
        registry + name + '/-/' + name.split('/').pop() + '-' + version + '.tgz'
      const archive = sources.get(url)
      if (!archive) {
        records[id] = record
        continue
      }
      const key = name + '@file:' + archive
      if (Object.hasOwn(records, key)) throw new Error('Duplicate locked package: ' + key)
      ids.set(id, {name, key, archive})
      const hash = createHash('sha512')
      for await (const data of createReadStream(archive)) hash.update(data)
      records[key] = {...record, name, version, resolution: {
        tarball: 'file:' + archive, integrity: 'sha512-' + hash.digest('base64')
      }}
    }
    function split(id) {
      const pos = id.indexOf('(')
      return pos < 0 ? [id, ''] : [id.slice(0, pos), id.slice(pos)]
    }
    const overrides = pnpmLock.overrides || {}
    const selectors = Object.keys(overrides)
    const overridden = new Map()
    function matchesOverride(selector, name, declared) {
      if (typeof declared !== 'string') return false
      if (selector === name) return true
      if (!selector.startsWith(name + '@')) return false
      const range = selector.slice(name.length + 1)
      const spec = declared.startsWith('catalog:')
        ? pnpmLock.catalogs?.[declared.slice(8) || 'default']?.[name]?.specifier
        : declared
      return range === spec || (semver.validRange(range) && semver.validRange(spec) &&
        semver.intersects(range, spec))
    }
    function dependencies(record, manifest) {
      for (const field of ['dependencies', 'optionalDependencies', 'devDependencies']) {
        for (const [name, pin] of Object.entries(record[field] || {})) {
          const [base, peers] = split(manifest ? pin.version : pin)
          const info = ids.get(name + '@' + base) || ids.get(base)
          if (!info) continue
          const local = 'file:' + info.archive
          const ref = (info.name === name ? local : info.key) + peers
          if (!manifest) {
            record[field][name] = ref
            continue
          }
          // With autoInstallPeers, the lock lists peer-only declarations
          // under dependencies even though the manifest does not.
          const source = field === 'dependencies' && pnpmLock.settings?.autoInstallPeers &&
            !Object.hasOwn(manifest.dependencies || {}, name) ? manifest.peerDependencies : manifest[field]
          const declared = source?.[name]
          const applicable = selectors.filter(key => matchesOverride(key, name, declared))
          if (declared === undefined ||
              (declared !== pin.specifier && !applicable.some(key => overrides[key] === pin.specifier)))
            throw new Error('Outdated pnpm specifier for ' + name)
          for (const key of applicable) overridden.set(key, name)
          pin.version = ref
          source[name] = pin.specifier = local
        }
      }
    }
    pnpmLock.packages = records
    const snapshots = {}
    for (const [id, record] of Object.entries(pnpmLock.snapshots || {})) {
      const [base, peers] = split(id)
      dependencies(record)
      snapshots[(ids.get(base)?.key || base) + peers] = record
    }
    pnpmLock.snapshots = snapshots
    // pnpm validates local archive references against importer declarations.
    // Expose only the archives selected above, and keep the original ranges
    // available for later build phases and runtime dependency selection.
    const saved = []
    async function temporary(file, value, yaml = false) {
      const dir = await fs.mkdtemp(path.join(path.dirname(file), '.guix-node-'))
      const original = path.join(dir, 'original')
      await fs.rename(file, original)
      saved.push([file, original, dir])
      await replaceWorkspaceFile(file, JSON.stringify(value), yaml && (yq || 'yq'))
    }
    try {
      const root = await fs.realpath('.')
      for (const [dir, importer] of Object.entries(pnpmLock.importers)) {
        let file, pkg
        try {
          const parent = await fs.realpath(dir)
          if (parent !== root && !parent.startsWith(root + path.sep))
            throw new Error('Importer outside workspace: ' + dir)
          file = path.join(parent, 'package.json')
          pkg = JSON.parse(await fs.readFile(file, 'utf8'))
        } catch (error) {
          // Partial checkouts can retain absent projects in the frozen lock.
          if (error.code === 'ENOENT' && dir !== '.') continue
          throw error
        }
        dependencies(importer, pkg)
        await temporary(file, pkg)
      }
      if (overridden.size) {
        const file = 'pnpm-workspace.yaml'
        const workspace = JSON.parse(execFileSync(yq || 'yq', ['-o=json', '.', file]))
        // A direct override would replace the file specifier again. Keep
        // unrelated overrides and catalogs intact for pnpm to validate.
        for (const [selector, name] of overridden) {
          const spec = workspace.overrides?.[selector]
          const catalog = spec?.startsWith('catalog:') && (spec.slice(8) || 'default')
          const range = catalog === 'default' ? workspace.catalog?.[name] : workspace.catalogs?.[catalog]?.[name]
          if ((catalog ? range : spec) !== overrides[selector])
            throw new Error('Outdated pnpm override for ' + selector)
          delete workspace.overrides[selector]
          delete overrides[selector]
        }
        await temporary(file, workspace, true)
      }
      await temporary(lock, pnpmLock, true)
      execFileSync(install[0], install.slice(1), {stdio: 'inherit'})
    } finally {
      for (const [file, original, dir] of saved.reverse()) {
        await fs.rename(original, file)
        await fs.rmdir(dir)
      }
    }
    return
  }
  for (const root of roots) {
    for (const field of ['dependencies', 'optionalDependencies', 'devDependencies']) {
      for (const [name, pin] of Object.entries(root[field] || {})) {
        if (!/^[a-z][a-z0-9._-]*$/i.test(pin.specifier)) continue
        const version = pin.version.split('(')[0]
        if (!semver.valid(version)) continue
        const tags = lockedTags[name] ||= Object.create(null)
        if (tags[pin.specifier] && tags[pin.specifier] !== version)
          throw new Error('Conflicting locked tag for ' + name + '@' + pin.specifier)
        tags[pin.specifier] = version
      }
    }
  }
  const packages = new Map()
  const git = new Map()
  for (const [url, archive] of entries) {
    const pkg = await manifest(archive)
    const pin = /^git\+ssh:\/\/git@github\.com\/(.+)\.git#(.+)$/.exec(url)
    const codeload = /^https:\/\/codeload\.github\.com\/(.+)\/tar\.gz\/([a-f0-9]{40})$/.exec(url)
    if (codeload) git.set('https://github.com/' + codeload[1] + '#' + codeload[2], 'file:' + archive)
    if (pin) {
      const shorthand = pin[1] + '#' + pin[2]
      for (const spec of [url, shorthand, 'github:' + shorthand]) git.set(spec, 'file:' + archive)
      continue
    }
    git.set(url, 'file:' + archive)
    pkg.dist = { tarball: 'file:' + archive }
    const parts = typeof pkg.name === 'string' ? pkg.name.split('/') : []
    if (!(parts.length === 1 || (parts.length === 2 && parts[0].startsWith('@'))) ||
        parts.some(part => !part || part === '.' || part === '..') || !semver.valid(pkg.version))
      throw new Error('Invalid package name or version in ' + archive)
    if (!packages.has(pkg.name)) packages.set(pkg.name, Object.create(null))
    const previous = packages.get(pkg.name)[pkg.version]
    if (previous && previous.dist.tarball !== pkg.dist.tarball)
      throw new Error('Conflicting archives for ' + pkg.name + '@' + pkg.version)
    packages.get(pkg.name)[pkg.version] = pkg
  }
  if (!lock && git.size) await patchWorkspace('.', git)

  const major = kind === 'npm' ? 0 : Number(execFileSync(manager[0], [...manager.slice(1), '--version'], {encoding:'utf8'}).trim().split('.')[0])
  if (kind !== 'npm' && ![10, 12].includes(major)) throw new Error('Unsupported pnpm metadata format: ' + major)
  if (major === 10) {
    const mirror = path.join(process.env.XDG_CACHE_HOME, 'pnpm')
    await fs.mkdir(mirror, { recursive: true })
    for (const name of ['metadata-full-v1.3', 'metadata-ff-v1.3'])
      await fs.symlink('metadata-v1.3', path.join(mirror, name))
  }
  if (major === 12) {
    // pnpm consults full registry metadata for some resolutions, including
    // optional dependencies. Both views describe the same local archives.
    const mirror = path.join(process.env.XDG_CACHE_HOME, 'pnpm', 'v12')
    await fs.mkdir(mirror, { recursive: true })
    await fs.symlink('metadata', path.join(mirror, 'metadata-full'))
  }
  for (const [name, versions] of packages) {
    for (const pkg of Object.values(versions)) replaceGitDependencies(pkg, git)
    const sorted = Object.keys(versions).sort(semver.rcompare)
    const tags = { latest: sorted.find(v => !semver.prerelease(v)) || sorted[0], ...lockedTags[name] }
    const doc = { name, versions, 'dist-tags': tags }
    if (kind === 'npm') {
      const url = registry + name.replace('/', '%2f')
      await fromNpm('cacache').put(path.join(process.env.npm_config_cache, '_cacache'),
        'make-fetch-happen:request-cache:' + url, Buffer.from(JSON.stringify(doc)),
        { metadata: { url, reqHeaders: {accept: 'application/json'}, resHeaders: {'content-type':'application/json'}, options: {compress: true}, time: 1 } })
    } else {
      let data, relative
      if (major === 10) {
        relative = path.join('metadata-v1.3/registry.npmjs.org', name + '.json')
        data = JSON.stringify(doc)
      } else {
        relative = path.join('v12/metadata/https%3A+registry.npmjs.org', name + '.jsonl')
        const bodies = [], offsets = []
        let offset = 0
        for (const version of sorted) {
          const body = Buffer.from(JSON.stringify(versions[version]))
          offsets.push([version, offset, body.length])
          bodies.push(body)
          offset += body.length
        }
        const header = Buffer.from(JSON.stringify({name, distTags: tags, versions: offsets}))
        data = Buffer.concat([Buffer.from('pnpm-meta-v1 2 ' + header.length + '\n{}'), header, ...bodies])
      }
      const file = path.join(process.env.XDG_CACHE_HOME, 'pnpm', relative)
      await fs.mkdir(path.dirname(file), {recursive: true})
      await fs.writeFile(file, data)
    }
  }
}
main().catch(error => { console.error(error); process.exitCode = 1 })
