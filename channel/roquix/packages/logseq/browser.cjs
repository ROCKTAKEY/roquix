// Build the standalone scripts used by index.html and the web workers.
const fs = require('node:fs');
const path = require('node:path');
const {execFileSync} = require('node:child_process');
const og = process.argv[2] === 'og';
const read = file => fs.readFileSync(file, 'utf8');
const write = (file, text) => fs.writeFileSync(file, text);
const npm = name => 'node_modules/' + name;
const version = name => JSON.parse(read(npm(name + '/package.json'))).version;
const src = 'assets/';
const out = 'resources/js/';
fs.mkdirSync(out + "glide", {recursive: true});
function bundle(file, global, code, flags = []) {
  const dest = out + file + '.js';
  fs.rmSync(dest, {force: true});
  execFileSync('esbuild', [
    '--preserve-symlinks', '--bundle', '--minify', '--target=chrome120', '--log-level=error',
    '--define:process.env.NODE_ENV="production"', '--outfile=' + dest,
    '--global-name=' + global, ...flags
  ], {input: code, stdio: ['pipe', 'inherit', 'inherit']});
}
// Select the same browser forks as React's scripts/rollup/forks.js.
// Compile Flow before esbuild resolves the cross-package imports.
const babel = require('@babel/core');
const strip = require('./assets/strip');
function transform(file, plugins = [strip], parserOpts = {}) {
  return babel.transformSync(read(file), {plugins, parserOpts, babelrc: false, configFile: false}).code;
}

function prepareReact() {
  const root = './assets/facebook/packages/';
  const expected = og ? '17.0.2' : '19.2.6';
  for (const name of ['react', 'react-dom']) {
    if (version(name) !== expected)
      throw Error('React source and lock versions disagree: ' + name);
  }
  const plugins = [strip];
  if (og) {
    // Babel now validates the raw text of template literals.
    const plugin = './assets/facebook/scripts/error-codes/transform-error-messages.js';
    write(plugin, read(plugin).replace('{raw, cooked: String.raw({raw})}',
      "{raw: raw.replaceAll('`', '\\\\`'), cooked: raw}"));
    plugins.push(require(plugin));
    write(root + 'shared/ReactVersion.js', 'export default ' + JSON.stringify(expected));
    write(root + 'scheduler/src/SchedulerHostConfig.js',
          "export * from './forks/SchedulerHostConfig.default'");
    for (const name of ['ReactFiberReconciler', 'ReactFiberHotReloading']) {
      const path = root + 'react-reconciler/src/' + name;
      fs.copyFileSync(path + '.old.js', path + '.js');
    }
  }
  const config = og ? 'ReactFiberHostConfig' : 'ReactFiberConfig';
  write(root + 'react-reconciler/src/' + config + '.js',
        "export * from './forks/" + config + ".dom'");
  const packages = ['react', 'react-dom', 'scheduler', 'shared', 'react-reconciler'];
  if (!og) packages.push('react-dom-bindings', 'react-client');
  for (const name of packages) {
    const dir = root + name + '/';
    for (const file of fs.readdirSync(dir, {recursive: true})) {
      if (!file.endsWith('.js') || file.includes('__') || file.includes('/test')) continue;
      if (!og) {
        // Normalize type-only syntax introduced after Babel 7's Flow parser.
        write(dir + file, read(dir + file)
          .replace(/\bcomponent\((\.\.\.props: any)?\)/g, 'any')
          .replace(/declare const /g, 'declare var ')
          .replace(/(false|true|0) as (number|boolean)/g, '$1')
          .replace(/declare function isArray<T>[^;]*;/, '')
          .replace(/export type Awaited<T> = [\s\S]*?: T; \/\/ non-thenable/, ''));
      }
      write(dir + file, transform(dir + file, plugins));
    }
  }
}

if (process.argv[3] === 'react') {
  prepareReact();
  for (const file of ['react-is/src/ReactIs.js', 'shared/isValidElementType.js',
                      'shared/ReactSymbols.js']) {
    const source = 'assets/react-is/packages/' + file;
    write(source, transform(source));
  }
  if (og) {
    const dir = npm('react-draggable/lib/');
    for (const file of fs.readdirSync(dir, {recursive: true})) {
      if (file.endsWith('.js')) write(dir + file, transform(dir + file, [strip], {plugins: ['jsx']}));
    }
  }
  process.exit(0);
}

const entry = file => 'module.exports = require("./' + file + '").default';
bundle('eventemitter3.umd.min', 'EventEmitter3', 'module.exports = require("eventemitter3")');
bundle('magic_portal', 'MagicPortal', entry(src + 'portal/index.js'));
bundle('html2canvas.min', 'html2canvas', entry(src + 'html/src/index.ts'));
bundle('lightning-fs.min', 'LightningFS', 'module.exports = require("@isomorphic-git/lightning-fs/src/index.js")');
bundle('photoswipe.umd.min', 'PhotoSwipe', entry(npm('photoswipe/src/js/photoswipe.js')));
bundle('photoswipe-lightbox.umd.min', 'PhotoSwipeLightbox', entry(npm('photoswipe/src/js/lightbox/lightbox.js')));
bundle('glide/glide.min', 'Glide', entry((og ? src + 'glide' : npm('@glidejs/glide')) + '/entry/entry-complete.js'));
bundle(og ? 'marked.min' : 'marked.umd', 'marked',
  'module.exports = require("./' + (og ? npm('marked/src/marked.js') : src + 'marked/src/marked.ts') + '")');

// interact.js checks generated files into the same directories as TypeScript.
const interact = src + 'interact/packages/@interactjs';
for (const name of fs.readdirSync(interact, {recursive: true})) {
  if (name.endsWith('.js')) fs.unlinkSync(path.join(interact, name));
}
bundle('interact.min', 'interact', entry(interact + '/interactjs/index.ts'), [
  '--alias:@interactjs=./' + interact,
  '--define:process.env.npm_package_version=' + JSON.stringify(version('interactjs'))
]);

// Follow highlight.js's "common" browser language selection.
const major = og ? 10 : 11;
const hl = './assets/hl' + major + '/src/';
let highlight = 'const hljs = require("' + hl + 'highlight.js").default;\n';
for (const file of fs.readdirSync(hl + 'languages').sort()) {
  const source = hl + 'languages/' + file;
  if (file.endsWith('.js') && /^\s*Category:.*\bcommon\b/m.test(read(source))) {
    highlight += 'hljs.registerLanguage("' + file.slice(0, -3) + '", require("' + source + '").default);\n';
  }
}
bundle('highlight.min', 'hljs', highlight + 'module.exports = hljs;', [
  '--alias:deep-freeze-es6=./assets/freeze' + major
]);

if (og) {
  // These two OG main-process libraries also use Flow. Retain the
  // module layout so that Node resolves each dependency from its caller.
  for (const name of ['global-agent', 'roarr']) {
    const dir = src + name + '/src/';
    for (const file of fs.readdirSync(dir, {recursive: true})) {
      if (!file.endsWith('.js') || file.includes('__')) continue;
      const dest = src + name + '/dist/' + file;
      fs.mkdirSync(path.dirname(dest), {recursive: true});
      write(dest, execFileSync('esbuild', ['--format=cjs', '--platform=node'],
                               {input: transform(dir + file)}));
    }
  }
  // The 0.16.22 KaTeX sources use Flow. Later releases use TypeScript.
  fs.mkdirSync('assets/katex');
  for (const file of ['katex.js', ...fs.readdirSync(npm('katex/src'), {recursive: true})
         .filter(name => name.endsWith('.js')).map(name => 'src/' + name)]) {
    const dest = 'assets/katex/' + file;
    fs.mkdirSync(path.dirname(dest), {recursive: true});
    write(dest, transform(npm('katex/' + file)));
  }
}
bundle('katex.min', 'katex', entry(og ? 'assets/katex/katex.js' : npm('katex/katex.ts')),
       ['--define:__VERSION__=' + JSON.stringify(version('katex'))]);
write('assets/katex-global.js', 'export default window.katex;');
bundle('mhchem.min', 'mhchem', 'import "./node_modules/katex/contrib/mhchem/mhchem.js";',
       ['--alias:katex=./assets/katex-global.js']);

if (og) {
  const {compile} = require('./assets/svelte/compiler.js');
  fs.cpSync(npm('shepherd.js/src/js'), 'assets/shepherd', {recursive: true});
  const components = 'assets/shepherd/components/';
  for (const name of fs.readdirSync(components)) {
    if (!name.endsWith('.svelte')) continue;
    const file = components + name;
    const source = read(file).replace(/<style global>[\s\S]*?<\/style>/g, '');
    write(file, compile(source, {filename: file, css: false}).js.code);
  }
  bundle('shepherd.min', 'Shepherd', entry('assets/shepherd/shepherd.js'),
         ['--loader:.svelte=js', '--alias:svelte=./assets/svelte']);
  // Parcel's UI target aliases both React packages to renderer globals.
  write('assets/react.js', 'module.exports = window.React');
  bundle('react.production.min', 'React', 'module.exports = require("react")');
  bundle('react-dom.production.min', 'ReactDOM', 'module.exports = require("react-dom")',
         ['--alias:react=./assets/react.js']);
  bundle('reveal', 'Reveal', entry(npm('reveal.js/js/index.js')), ['--alias:fitty=./assets/fitty/src/fitty.js']);
} else {
  bundle('prop-types.min', 'PropTypes', 'module.exports = require("prop-types")');
  bundle('purify', 'DOMPurify', entry(npm('dompurify/src/purify.ts')),
         ['--define:VERSION=' + JSON.stringify(version('dompurify'))]);
}

// Logseq supplies its custom SVGs only inside a Parcel bundle. Extract
// literal geometry and symbolic prop references without executing any JS.
function extensions() {
  const tree = require('@babel/parser').parse(read(out + 'tabler.ext.js'));
  const icons = {};
  function svg(call, params) {
    const [tag, props] = call.arguments;
    if (!['svg', 'path', 'circle', 'rect', 'g', 'defs', 'clipPath'].includes(tag.value))
      throw Error('unexpected icon element');
    const attrs = {};
    const children = [];
    for (const prop of props.properties) {
      if (prop.type === 'SpreadElement') continue;
      const key = prop.key.name;
      const value = prop.value;
      if (key === 'children') {
        for (const child of value.elements || [value]) children.push(svg(child, params));
      } else if (value.type === 'Identifier' && params[value.name]) {
        attrs[key] = '$' + params[value.name];
      } else if (['StringLiteral', 'NumericLiteral'].includes(value.type)) {
        attrs[key] = value.value;
      } else throw Error('unexpected SVG attribute: ' + key);
    }
    return [tag.value, attrs, children];
  }
  function visit(node) {
    if (!node || typeof node !== 'object') return;
    if (node.type === 'AssignmentExpression' && node.left.object?.property?.name === 'tablerIcons') {
      const fn = node.right;
      const params = {};
      for (const prop of fn.params[0].properties) {
        if (prop.type === 'ObjectProperty') params[prop.value.left.name] = prop.key.name;
      }
      icons[node.left.property.name] = svg(fn.body.body[0].argument, params);
    } else Object.values(node).forEach(visit);
  }
  visit(tree);
  if (!icons.IconAddLink || !icons.IconBlock) throw Error('missing Logseq icons');
  return icons;
}

// Emit ordinary React calls at build time. Only the SVG attributes that
// depend on component props need to be evaluated by the renderer.
function element([tag, attrs, children]) {
  const props = Object.entries(attrs).map(([key, value]) => {
    const expression = /^\$(size|color|color2|stroke)$/.test(value)
      ? value.slice(1) : JSON.stringify(value);
    return JSON.stringify(key) + ':' + expression;
  });
  if (tag === 'svg') props.push('...rest');
  const args = [JSON.stringify(tag), '{' + props.join(',') + '}', ...children.map(element)];
  return 'React.createElement(' + args.join(',') + ')';
}

function buildIcons(file, icons, stroke) {
  const source = [
    'const React = ' + (og ? 'window.React' : 'require("react")'),
    'const icons = module.exports = window.tablerIcons || {}'
  ];
  for (const [name, tree] of Object.entries(icons)) {
    source.push(`icons[${JSON.stringify(name)}] = ({size = 24, color = 'currentColor',
      color2 = 'white', stroke = ${stroke}, ...rest} = {}) => ${element(tree)}`);
  }
  bundle(file, 'tablerIcons', source.join(';\n'));
}
if (og) buildIcons('tabler.min', require('./assets/tabler.json'), 2);
buildIcons('tabler.ext', extensions(), 0);
