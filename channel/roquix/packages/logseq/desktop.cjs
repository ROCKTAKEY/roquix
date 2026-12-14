// Rebuild the JavaScript distributions used by the Electron main process.
const fs = require('node:fs');
const {execFileSync} = require('node:child_process');
const path = require('node:path');
function build(source, output, format, ...flags) {
  execFileSync('esbuild', [source, '--platform=node', '--bundle', '--minify',
    '--format=' + format, '--outfile=' + output, ...flags], {stdio: 'inherit'});
}

const modules = 'node_modules/';
const manifest = JSON.parse(fs.readFileSync('package.json'));
if (manifest.dependencies['@sentry/electron']) {
  // Neither telemetry client is imported by the OG desktop entry point.
  const main = fs.readFileSync('electron.js', 'utf8');
  for (const name of ['@sentry/electron', 'posthog-js']) {
    if (main.includes(name)) throw Error('review new desktop dependency: ' + name);
    delete manifest.dependencies[name];
  }
  fs.writeFileSync('package.json', JSON.stringify(manifest));
  for (const dir of ['@sentry', 'posthog-js']) fs.rmSync(modules + dir, {recursive: true});
} else {
  const joda = modules + '@js-joda/core/';
  for (const [file, format] of [['js-joda.js', 'cjs'], ['js-joda.esm.js', 'esm']]) {
    const output = joda + 'dist/' + file;
    fs.unlinkSync(output);
    build(joda + 'src/js-joda.js', output, format);
  }

  // fetch-blob uses the ES2018 ponyfill if native Web Streams are missing.
  const streams = modules + 'web-streams-polyfill/dist/';
  const source = '../.browser/assets/streams/src/';
  for (const file of fs.readdirSync(streams)) {
    if (file.endsWith('.map')) fs.unlinkSync(streams + file);
    const match = /^(polyfill|ponyfill)(?:\.es6|\.es2018)?\.(m?js)$/.exec(file);
    if (!match) continue;
    fs.unlinkSync(streams + file);
    build(source + match[1] + '.ts', streams + file, match[2] === 'js' ? 'cjs' : 'esm',
          '--define:DEBUG=false', '--alias:@@target=' + path.resolve(source, 'target/es2018'));
  }
}
