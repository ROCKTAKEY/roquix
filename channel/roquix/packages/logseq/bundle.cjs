// Use the same source-built webpack as the web worker.  The upstream Vite
// configuration requires a prebuilt native Rolldown binding.
const path = require('node:path');
const webpack = require('webpack');
const cli = process.argv[2] === 'cli';
const name = cli ? 'logseq-cli' : 'db-worker-node';
webpack({
  target: 'node22',
  mode: 'production',
  entry: cli ? './cli/_build/default/bin/logseq_cli_melange/bin/main.js'
             : './static/db-worker-node.js',
  output: {
    path: path.resolve(cli ? 'cli/_build/default/dist' : 'dist'),
    filename: name + '.js',
    library: { type: 'commonjs2' }
  },
  externals: cli ? [] : ['@zvec/zvec', 'keytar', 'ws'],
  externalsType: 'commonjs',
  plugins: [
    new webpack.optimize.LimitChunkCountPlugin({maxChunks: 1}),
    new webpack.DefinePlugin({
      LOGSEQ_CLI_BUILD_TIME: JSON.stringify(process.env.LOGSEQ_BUILD_TIME),
      LOGSEQ_CLI_REVISION: JSON.stringify(process.env.LOGSEQ_REVISION)
    })
  ]
}, (err, stats) => {
  if (err) throw err;
  console.log(stats.toString({modules: false}));
  if (stats.hasErrors()) process.exitCode = 1;
});
