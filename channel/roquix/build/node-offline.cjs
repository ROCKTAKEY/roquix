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
async function replaceWorkspaceJson(file, value, yamlEncoder) {
  const dir = await fs.mkdtemp(path.join(path.dirname(file), '.guix-node-'))
  try {
    const replacement = path.join(dir, 'replacement')
    await fs.writeFile(replacement, JSON.stringify(value))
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
      if (replaceGitDependencies(pkg, git)) await replaceWorkspaceJson(file, pkg)
    }
  }
}

async function main() {
  let input = ''
  for await (const chunk of process.stdin) input += chunk
  const { entries, lock, pnpmLock, yq, omitDev, roots = [] } = JSON.parse(input)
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
    await replaceWorkspaceJson(lock, doc)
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
      ids.set(id, {name, key})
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
    function reference(name, value) {
      const [base, peers] = split(value)
      const info = ids.get(name + '@' + base) || ids.get(base)
      if (!info) return value
      return (info.name === name ? info.key.slice(name.length + 1) : info.key) + peers
    }
    function dependencies(record, root) {
      for (const field of ['dependencies', 'optionalDependencies', 'devDependencies']) {
        for (const [name, pin] of Object.entries(record[field] || {})) {
          if (root) pin.version = reference(name, pin.version)
          else record[field][name] = reference(name, pin)
        }
      }
    }
    pnpmLock.packages = records
    const snapshots = {}
    for (const [id, record] of Object.entries(pnpmLock.snapshots || {})) {
      const [base, peers] = split(id)
      dependencies(record, false)
      snapshots[(ids.get(base)?.key || base) + peers] = record
    }
    pnpmLock.snapshots = snapshots
    for (const root of Object.values(pnpmLock.importers)) dependencies(root, true)
    await replaceWorkspaceJson(lock, pnpmLock, yq || 'yq')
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
