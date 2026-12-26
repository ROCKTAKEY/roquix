// Run with node tests/node-offline.mjs NPM_ROOT PNPM_EXECUTABLE [YARN_CLASSIC_EXECUTABLE].
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import {createRequire} from 'node:module'
import {fileURLToPath} from 'node:url'

const [npmRoot, pnpm, yarn] = process.argv.slice(2)
const npm = path.join(npmRoot, 'bin/npm-cli.js')
const tar = createRequire(path.join(npmRoot, 'package.json'))('tar')
const helper = fileURLToPath(new URL('../channel/roquix/build/node-offline.cjs', import.meta.url))
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'node-offline-'))
const url = (name, version) => `https://registry.npmjs.org/${name}/-/${name.split('/').pop()}-${version}.tgz`
const write = (file, obj) => fs.writeFileSync(file, JSON.stringify(obj))
const entries = []
const packages = [
  ['shared', '1.0.0'], ['shared', '1.1.0'],
  ['alpha', '1.0.0', {shared: '^1'}], ['bravo', '1.0.0', {shared: '^1'}],
]
try {
  fs.mkdirSync(path.join(tmp, 'package'))
  for (const [name, version, dependencies] of packages) {
    write(path.join(tmp, 'package/package.json'), {name, version, dependencies})
    const archive = path.join(tmp, `${name}-${version}.tgz`)
    await tar.c({gzip: true, cwd: tmp, file: archive}, ['package'])
    entries.push([url(name, version), archive])
  }
  if (yarn) {
    const cwd = path.join(tmp, 'yarn')
    fs.mkdirSync(cwd)
    const commit = '0123456789012345678901234567890123456789'
    const git = 'https://github.com/example/alpha.git'
    const manifest = {name: 'app', version: '1.0.0', dependencies: {alpha: git}}
    write(path.join(cwd, 'package.json'), manifest)
    const original = path.join(tmp, 'yarn-original')
    const contents = [
      '# yarn lockfile v1', '', `"alpha@${git}":`, '  version "1.0.0"',
      `  resolved "${git}#${commit}"`, '  dependencies:', '    shared "^1"', '',
      'shared@^1:', '  version "1.0.0"',
      '  resolved "https://registry.yarnpkg.com/shared/-/shared-1.0.0.tgz"',
      '  integrity sha512-original', '',
    ].join('\n')
    fs.writeFileSync(original, contents, {mode: 0o444})
    fs.symlinkSync(original, path.join(cwd, 'yarn.lock'))
    const gitArchive = entries.find(([key]) => key === url('alpha', '1.0.0'))[1]
    const options = {cwd, env: {...process.env, HOME: cwd, YARN_CACHE_FOLDER: path.join(cwd, 'cache')}}
    execFileSync(process.execPath, [helper, npmRoot, 'yarn'], {...options,
      input: JSON.stringify({entries: [...entries, ['git+ssh://git@github.com/example/alpha.git#' + commit, gitArchive]], lock: 'yarn.lock'})})
    execFileSync(yarn, ['install', '--offline', '--frozen-lockfile', '--ignore-scripts'], options)
    assert.equal(fs.readFileSync(original, 'utf8'), contents)
    assert.equal(createRequire(path.join(cwd, 'node_modules/alpha/package.json'))('shared/package.json').version, '1.0.0')
  }
  for (const format of ['npm-v1', 'npm', 'pnpm', 'pnpm-workspace']) {
    const kind = format.split('-')[0]
    const cwd = path.join(tmp, format)
    fs.mkdirSync(cwd)
    const env = {...process.env, HOME: cwd, XDG_CACHE_HOME: path.join(cwd, 'cache'),
      npm_config_cache: path.join(cwd, 'npm-cache'), pnpm_config_minimum_release_age: '0',
      npm_config_offline: 'true', CI: 'true'}
    const options = {cwd, env}
    const manifest = {name:'app', version:'1.0.0', dependencies:{alpha:'next', bravo:'1'}}
    write(path.join(cwd, 'package.json'), manifest)
    const lock = kind === 'npm' ? 'package-lock.json' : 'pnpm-lock.yaml'
    const pnpmLock = {lockfileVersion:'9.0', settings:{autoInstallPeers:true, excludeLinksFromLockfile:false},
      importers:{'.':{dependencies:{alpha:{specifier:'next',version:'1.0.0'},bravo:{specifier:'1',version:'1.0.0'}}}},
      packages:{}, snapshots:{}}
    // Long peer snapshot IDs need explicit YAML keys when pnpm reads the lock.
    pnpmLock.snapshots['alpha@1.0.0' + '(shared@1.0.0)'.repeat(80)] = {}
    const npmLock = {lockfileVersion:3, packages:{'':manifest}}
    for (const [name, version, dependencies] of packages) {
      const key = name + '@' + version
      pnpmLock.packages[key] = {resolution:{integrity:'sha512-original'}}
      pnpmLock.snapshots[key] = dependencies ? {dependencies:{shared:name === 'alpha' ? '1.0.0' : '1.1.0'}} : {}
      const location = name === 'shared' && version === '1.1.0' ? 'bravo/node_modules/shared' : name
      npmLock.packages['node_modules/' + location] = {name, version, dependencies, resolved:url(name, version)}
    }
    const workspace = {
      packages: ['packages/*'], catalog: {alpha: '^1'},
      overrides: {bravo: '1.0.0', 'shared@^1': '1.0.0', 'shared@^2': '2.0.0'},
    }
    const child = {name: 'child', peerDependencies: {shared: '~1.0.0'},
                   dependencies: {alpha: 'catalog:', renamed: 'npm:bravo@1'}}
    if (format === 'pnpm') pnpmLock.importers['packages/omitted'] = {}
    if (format === 'pnpm-workspace') {
      fs.mkdirSync(path.join(cwd, 'packages/child'), {recursive: true})
      fs.mkdirSync(path.join(cwd, 'packages/no-manifest'))
      pnpmLock.importers['packages/no-manifest'] = {}
      write(path.join(cwd, 'packages/child/package.json'), child)
      write(path.join(cwd, 'pnpm-workspace.yaml'), workspace)
      pnpmLock.catalogs = {default: {alpha: {specifier: '^1', version: '1.0.0'}}}
      pnpmLock.overrides = workspace.overrides
      pnpmLock.importers['.'].dependencies.bravo.specifier = '1.0.0'
      pnpmLock.importers['packages/child'] = {dependencies: {
        shared: {specifier: '1.0.0', version: '1.0.0'},
        alpha: {specifier: 'catalog:', version: '1.0.0'},
        renamed: {specifier: 'npm:bravo@1', version: 'bravo@1.0.0'},
      }}
    }
    const original = path.join(tmp, format + '-original-lock')
    const upstream = kind === 'npm' ? npmLock : pnpmLock
    if (format === 'npm-v1') {
      upstream.lockfileVersion = 1
      const {packages} = upstream
      delete upstream.packages
      upstream.dependencies = {}
      for (const name of ['alpha', 'bravo', 'shared']) {
        const {version, resolved, dependencies} = packages['node_modules/' + name]
        upstream.dependencies[name] = {version, resolved, requires: dependencies}
      }
      upstream.dependencies.bravo.dependencies = {shared: packages['node_modules/bravo/node_modules/shared']}
    }
    write(original, upstream)
    fs.chmodSync(original, 0o444)
    fs.symlinkSync(original, path.join(cwd, lock))
    execFileSync(process.execPath, [helper, npmRoot, kind], {...options,
      input: JSON.stringify({entries, lock, pnpmLock,
        install: [pnpm, 'install', '--offline', '--frozen-lockfile', '--ignore-scripts']})})
    assert.equal(fs.readFileSync(original, 'utf8'), JSON.stringify(upstream))
    assert.equal(fs.lstatSync(path.join(cwd, lock)).isSymbolicLink(), kind === 'pnpm')
    if (kind === 'npm') {
      execFileSync(process.execPath, [npm, 'ci', '--offline', '--ignore-scripts'], options)
      execFileSync(process.execPath, [npm, 'ci', '--omit=dev', '--offline', '--ignore-scripts'], options)
    } else if (format === 'pnpm-workspace') {
      const restored = () => {
        for (const [file, value] of [['package.json', manifest], ['packages/child/package.json', child],
                                    ['pnpm-workspace.yaml', workspace], [lock, upstream]])
          assert.equal(fs.readFileSync(path.join(cwd, file), 'utf8'), JSON.stringify(value))
        assert.equal(fs.readlinkSync(path.join(cwd, lock)), original)
      }
      restored()
      assert.equal(createRequire(path.join(cwd, 'packages/child/package.json'))('renamed/package.json').name, 'bravo')
      const run = install => execFileSync(process.execPath, [helper, npmRoot, kind], {...options,
        stdio: 'pipe', input: JSON.stringify({entries, lock, pnpmLock, install})})
      assert.throws(() => run([process.execPath, '-e', 'throw Error("install failed")']), /install failed/)
      restored()
      const shared = pnpmLock.importers['packages/child'].dependencies.shared
      shared.specifier = '2.0.0'
      assert.throws(() => run([pnpm, '--version']), /Outdated pnpm specifier for shared/)
      shared.specifier = '1.0.0'
      restored()
      write(path.join(cwd, 'pnpm-workspace.yaml'), {...workspace, overrides: {...workspace.overrides, bravo: '2'}})
      assert.throws(() => run([pnpm, '--version']), /Outdated pnpm override/)
      write(path.join(cwd, 'pnpm-workspace.yaml'), workspace)
      restored()
      pnpmLock.importers['packages/child'].dependencies.alpha.specifier = 'stale'
      assert.throws(() => run([pnpm, '--version']), /Outdated pnpm specifier/)
      pnpmLock.importers['packages/child'].dependencies.alpha.specifier = 'catalog:'
      restored()
    }
    for (const [parent, expected] of [['alpha','1.0.0'],['bravo','1.1.0']]) {
      const entry = fs.realpathSync(path.join(cwd, 'node_modules', parent, 'package.json'))
      assert.equal(createRequire(entry)('shared/package.json').version, expected)
    }
  }
} finally {
  fs.rmSync(tmp, {recursive:true, force:true})
}
