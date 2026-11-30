// Bundle the upstream client-only dashboard for the Rust static file server.
const fs = require('node:fs')
const {execFileSync} = require('node:child_process')
const {createRequire} = require('node:module')
const tailwind = require('@tailwindcss/postcss')
const postcss = createRequire(require.resolve('@tailwindcss/postcss'))('postcss')

async function build() {
  fs.mkdirSync('out', {recursive: true})
  fs.cpSync('public', 'out', {recursive: true})
  fs.copyFileSync('src/app/favicon.ico', 'out/favicon.ico')
  const from = 'src/app/globals.css'
  const css = await postcss([tailwind()]).process(fs.readFileSync(from), {from})
  fs.writeFileSync('out/dashboard.css', css.css)
  fs.writeFileSync('entry.tsx', `
    import {createRoot} from 'react-dom/client'
    import Layout from './src/app/layout'
    import Dashboard from './src/app/page'
    createRoot(document.getElementById('dashboard')).render(<Layout><Dashboard/></Layout>)
  `)
  execFileSync('esbuild', ['entry.tsx', '--bundle', '--minify', '--jsx=automatic',
    '--loader:.css=empty', '--define:process.env.NODE_ENV="production"', '--outfile=out/dashboard.js'], {stdio:'inherit'})
  fs.writeFileSync('out/index.html', '<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>agent-browser</title><link rel="stylesheet" href="/dashboard.css"><script defer src="/dashboard.js"></script></head><body><div id="dashboard"></div></body></html>')
}
build().catch(error => {console.error(error); process.exitCode = 1})
