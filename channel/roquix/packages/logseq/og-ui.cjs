// The UI package's Parcel aliases refer to the renderer's React globals.
// Bundle the renderer's pinned React once so hooks use a single instance.
const fs = require('node:fs');
const esbuild = require('./tldraw/node_modules/esbuild');
const globals = {
  name: 'react-globals',
  setup(build) {
    build.onResolve({filter: /^react(-dom)?$/}, ({path}) => ({
      path, namespace: 'global'
    }));
    build.onLoad({filter: /.*/, namespace: 'global'}, ({path}) => ({
      contents: 'module.exports = window.' + (path === 'react' ? 'React' : 'ReactDOM')
    }));
  }
};

function bundle(entry, output, globalName, plugins = []) {
  return esbuild.build({
    entryPoints: [entry],
    outfile: 'resources/js/' + output + '.js',
    bundle: true, minify: true, globalName, plugins,
    jsx: 'automatic',
    inject: entry.startsWith('libs/') ? ['./process-shim.js'] : [],
    define: {
      'process.env.NODE_ENV': '"production"',
      LIB_VERSION: JSON.stringify(require('./libs/package.json').version)
    }
  });
}

async function build() {
  // esbuild 0.15 gives the package tsconfig priority over its JSX flag.
  const config = 'packages/ui/tsconfig.json';
  fs.writeFileSync(config, fs.readFileSync(config, 'utf8').replace('"preserve"', '"react-jsx"'));
  fs.writeFileSync('process-shim.js', "export {default as process} from 'process/browser.js'");
  await bundle('react', 'react.production.min', 'React');
  await bundle('./node_modules/react-dom/index.js', 'react-dom.production.min', 'ReactDOM', [globals]);
  await bundle('packages/ui/src/index.ts', 'ui', undefined, [globals]);
  await bundle('libs/src/LSPlugin.core.ts', 'lsplugin.core', 'LSPlugin');
  await bundle('libs/src/LSPlugin.user.ts', 'lsplugin.user', 'LSPluginEntry');
  for (const file of ['ui', 'lsplugin.core', 'lsplugin.user']) {
    require('node:child_process').execFileSync(process.execPath, ['--check', 'resources/js/' + file + '.js']);
  }
}

build().catch(error => { console.error(error); process.exitCode = 1; });
