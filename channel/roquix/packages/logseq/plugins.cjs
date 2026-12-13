// Build the SDK from libs/src with the renderer's TypeScript and webpack.
// The upstream production configs start an interactive bundle analyzer.
const path = require('node:path');
const webpack = require('webpack');
const output = path.resolve('resources/js');
webpack({
  mode: 'production',
  entry: {
    'lsplugin.core': {import: './libs/dist/LSPlugin.core.js', library: {type: 'umd', name: 'LSPlugin'}},
    'lsplugin.user': {import: './libs/dist/LSPlugin.user.js', library: {type: 'umd', name: 'LSPluginEntry'}},
    'eventemitter3.umd.min': {import: './node_modules/eventemitter3/index.js', library: {type: 'umd', name: 'EventEmitter3'}}
  },
  output: {path: output, filename: '[name].js'},
  plugins: [
    new webpack.ProvidePlugin({process: 'process/browser'}),
    new webpack.DefinePlugin({LIB_VERSION: JSON.stringify(require('./libs/package.json').version)})
  ]
}, (err, stats) => {
  if (err) throw err;
  console.log(stats.toString({modules: false}));
  if (stats.hasErrors()) process.exitCode = 1;
});
