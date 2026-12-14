// Use Electron's own window and file chooser to exercise the renderer.
if (process.type === 'browser') setImmediate(() => {
  const {app, dialog} = require('electron')
  const wait = ms => new Promise(resolve => setTimeout(resolve, ms))
  dialog.showOpenDialog = async () => ({canceled: false, filePaths: [process.env.TEST_GRAPH]})
  app.once('browser-window-created', (_, window) => {
    const web = window.webContents
    const og = process.env.TEST_EDITION === 'logseq-og'
    const ready = og ? 'db restored, setting up repo hooks' : 'app-init-spent-time'
    let initialized = false
    web.on('console-message', (event, details) => {
      const message = event.message || details?.message || details
      if (String(message).includes(ready)) initialized = true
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
        // Opening a folder while OG restores its demo graph races the restore.
        while (!initialized) await wait(250)
        if (og) {
          await until("!!document.querySelector('.choose, .select-file-wrap')")
          await run("document.querySelector('.choose, .select-file-wrap').click()")
          await until("!document.querySelector('.choose, .select-file-wrap')")
          for (const [page, text] of [['alpha', 'MarkdownToken987'], ['beta', 'OrgToken654']]) {
            await run('location.hash="#/page/' + page + '"')
            await until('document.body.innerText.includes("' + text + '")')
          }
        }
        // Verify the rebuilt browser globals, including dynamically loaded
        // math and slideshow scripts that startup alone does not exercise.
        const scripts = ['lightning-fs.min', 'katex.min', 'mhchem.min', 'glide/glide.min']
        if (og) scripts.push('eventemitter3.umd.min', 'reveal', 'shepherd.min', 'photoswipe.umd.min', 'photoswipe-lightbox.umd.min')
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
          "typeof LSPlugin.setupPluginCore === 'function'",
          "new EventEmitter3().on('test', () => {}).emit('test')",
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
