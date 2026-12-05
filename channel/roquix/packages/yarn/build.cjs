const babel = require('@babel/core');
const fs = require('node:fs');
const path = require('node:path');

function compile(source, output) {
  fs.mkdirSync(output, { recursive: true });
  for (const entry of fs.readdirSync(source, { withFileTypes: true })) {
    const input = path.join(source, entry.name);
    const target = path.join(output, entry.name);
    if (entry.isDirectory()) {
      compile(input, target);
    } else if (entry.name.endsWith('.tpl.js')) {
      fs.writeFileSync(target, 'module.exports = ' + JSON.stringify(fs.readFileSync(input, 'utf8')));
    } else if (entry.name.endsWith('.js')) {
      const { code } = babel.transformFileSync(input, {
        babelrc: false, configFile: false,
        plugins: ['@babel/plugin-transform-flow-strip-types', ['@babel/plugin-transform-modules-commonjs', { lazy: () => true }]],
      });
      fs.writeFileSync(target, code);
    } else {
      fs.copyFileSync(input, target);
    }
  }
}
compile('src', 'lib');
