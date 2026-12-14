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
const entry = file => 'module.exports = require("./' + file + '").default';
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
  // The 0.16.22 KaTeX sources use Flow. Later releases use TypeScript.
  const babel = require('@babel/core');
  const strip = require('./assets/strip');
  fs.mkdirSync('assets/katex');
  for (const file of ['katex.js', ...fs.readdirSync(npm('katex/src'), {recursive: true})
         .filter(name => name.endsWith('.js')).map(name => 'src/' + name)]) {
    const dest = 'assets/katex/' + file;
    fs.mkdirSync(path.dirname(dest), {recursive: true});
    write(dest, babel.transformSync(read(npm('katex/' + file)), {
      plugins: [strip], babelrc: false, configFile: false
    }).code);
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
  write('assets/extensions.json', JSON.stringify(icons));
}

extensions();
function buildIcons(file, data, stroke) {
  bundle(file, 'tablerIcons', `
    const React = ${og ? 'window.React' : 'require("react")'};
    const icons = window.tablerIcons || {};
    const geometry = require("./assets/${data}.json");
    for (const [name, tree] of Object.entries(geometry)) {
      icons[name] = ({size = 24, color = 'currentColor', color2 = 'white',
                      stroke = ${stroke}, ...rest} = {}) => {
        const params = {size, color, color2, stroke};
        function draw([tag, attrs, children]) {
          const props = {};
          for (const [k, v] of Object.entries(attrs)) {
            props[k] = typeof v === 'string' && v.startsWith('$') ? params[v.slice(1)] : v;
          }
          if (tag === 'svg') Object.assign(props, rest);
          return React.createElement(tag, props, ...children.map(draw));
        }
        return draw(tree);
      };
    }
    module.exports = icons;`);
}
if (og) buildIcons('tabler.min', 'tabler', 2);
buildIcons('tabler.ext', 'extensions', 0);
