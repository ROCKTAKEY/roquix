#!/bin/sh
# Run with logseq, logseq-og, Xvfb and dbus-run-session on PATH.
# Both launchers see only a disposable graph and profile.
set -eu
umask 077
work=$(mktemp -d /tmp/logseq-test.XXXXXX)
export HOME=$work
cd "$HOME"
export XDG_DATA_HOME=$HOME/data XDG_CONFIG_HOME=$HOME/config
export XDG_CACHE_HOME=$HOME/cache XDG_STATE_HOME=$HOME/state XDG_RUNTIME_DIR=$HOME/run
unset DBUS_SESSION_BUS_ADDRESS SESSION_MANAGER XAUTHORITY
mkdir -p "$XDG_RUNTIME_DIR" graph/pages
printf '%s\n' '- MarkdownToken987 [[Beta]]' >graph/pages/Alpha.md
printf '%s\n' '* OrgToken654 [[Alpha]]' >graph/pages/Beta.org
sha256sum graph/pages/* >before
Xvfb -displayfd 3 -screen 0 1280x800x24 -nolisten tcp 3>display &
server=$!
trap 'kill "$server" 2>/dev/null || true; wait "$server" || true; cd /; rm -rf "$work"' EXIT
timeout 30 sh -c 'until test -s display; do sleep 0.2; done'
export DISPLAY=:$(cat display)
export TEST_GRAPH=$HOME/graph

# Use Electron's own window and file chooser to exercise the renderer.
cat >probe.cjs <<'JS'
if (process.type === 'browser') setImmediate(() => {
  const {app, dialog} = require('electron')
  const wait = ms => new Promise(resolve => setTimeout(resolve, ms))
  dialog.showOpenDialog = async () => ({canceled: false, filePaths: [process.env.TEST_GRAPH]})
  app.once('browser-window-created', (_, window) => {
    const web = window.webContents
    let initialized = false
    web.on('console-message', (event, details) => {
      const message = event.message || details?.message || details
      if (String(message).includes('app-init-spent-time')) initialized = true
    })
    const run = script => web.executeJavaScript(script)
    const until = async script => {
      for (let i = 0; i < 80; i++) {
        if (await run(script)) return
        await wait(250)
      }
      throw Error(script)
    }
    web.once('did-finish-load', async () => {
      try {
        if (process.env.TEST_EDITION === 'logseq-og') {
          await until("!!document.querySelector('.choose, .select-file-wrap')")
          await run("document.querySelector('.choose, .select-file-wrap').click()")
          await until("!document.querySelector('.choose, .select-file-wrap')")
          for (const [page, text] of [['alpha', 'MarkdownToken987'], ['beta', 'OrgToken654']]) {
            await run('location.hash="#/page/' + page + '"')
            await until('document.body.innerText.includes("' + text + '")')
          }
        } else {
          while (!initialized) await wait(250)
        }
        // Verify the rebuilt browser globals, including dynamically loaded
        // math and slideshow scripts that startup alone does not exercise.
        const og = process.env.TEST_EDITION === 'logseq-og'
        const scripts = ['lightning-fs.min', 'katex.min', 'mhchem.min', 'glide/glide.min']
        if (og) scripts.push('reveal', 'shepherd.min', 'photoswipe.umd.min', 'photoswipe-lightbox.umd.min')
        else scripts.push('purify')
        for (const name of scripts) {
          await run(`new Promise((resolve, reject) => {
            const script = document.createElement('script')
            script.onload = () => resolve(true)
            script.onerror = () => reject(Error('loading ${name}'))
            script.src = './js/${name}.js'
            document.head.appendChild(script)
          })`)
        }
        const checks = [
          "typeof LightningFS === 'function'",
          "typeof MagicPortal === 'function'",
          "typeof interact === 'function'",
          "typeof html2canvas === 'function'",
          "typeof PhotoSwipe === 'function' && typeof PhotoSwipeLightbox === 'function'",
          "typeof Glide === 'function'",
          "marked.parse('**test**').includes('<strong>test</strong>')",
          "hljs.getLanguage('sql') && hljs.getLanguage('kotlin')",
          "katex.renderToString(String.raw`\\ce{H2O}`).includes('katex')",
          "tablerIcons.IconBlock({size: 17}).props.width === 17",
          ...(og ? ["typeof tablerIcons.IconArrowBottomBar === 'function'",
                    "tablerIcons.IconArrowLeft({}).type === 'svg'",
                    "typeof Reveal === 'function' && typeof Shepherd.Tour === 'function'"]
                 : ["DOMPurify.sanitize('<b onclick=x>ok</b>') === '<b>ok</b>'",
                    "typeof PropTypes.string === 'function'"])
        ]
        for (const check of checks) {
          if (!await run('Boolean(' + check + ')')) throw Error(check)
        }
        console.log('Logseq window checked')
        app.quit()
      } catch (error) {
        console.error(error)
        app.exit(1)
      }
    })
  })
})
JS

run_desktop() {
  if ! timeout -k 3 75 dbus-run-session -- env TEST_EDITION="$1" \
      NODE_OPTIONS="--require=$HOME/probe.cjs" "$1" --disable-gpu --enable-logging >"$2" 2>&1 ||
      ! grep -q 'Logseq window checked' "$2" ||
      grep -E 'Uncaught (TypeError|ReferenceError|SyntaxError)' "$2"; then
    tail -c 2500 "$2" >&2
    exit 1
  fi
  sha256sum -c before
}

run_desktop logseq-og og.log
run_desktop logseq create.log
grep 'app-init-spent-time' create.log
database=$XDG_DATA_HOME/logseq-beta/logseq/graphs/Demo/db.sqlite
test -s "$database"
inode=$(stat -c %i "$database")
run_desktop logseq reopen.log
grep ':db-restored' reopen.log
test "$(stat -c %i "$database")" = "$inode"
