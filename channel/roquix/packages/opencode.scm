(define-module (roquix packages opencode)
  #:use-module ((roquix build-system node) #:select (node-inputs))
  #:use-module (roquix packages opencode-native)
  #:use-module ((roquix packages node-xyz) #:select (node-ffi-rs-native))
  #:use-module ((roquix packages wasm) #:select (photon-wasm pierre-highlights-wasm))
  #:use-module ((roquix packages node-wasm) #:select (opencode-docx opencode-pptx-xlsx shiki-oniguruma-wasm))
  #:use-module (gnu packages python)
  #:use-module (roquix build-system bun)
  #:use-module (guix packages)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module (gnu packages icu4c)
  #:use-module (gnu packages node)
  #:use-module (gnu packages rust-apps))

(define %opencode-version
  "2.5.1")

(define %opencode-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/anomalyco/opencode")
          (commit (string-append "v" %opencode-version))))
    (file-name (git-file-name "opencode" %opencode-version))
    (sha256 (base32 "0rrkhkmyvbfa8gvgskrzm0ysd15licswqyfpxf26s8qprgxqgrsz"))))

(define-public opencode
  (package
    (name "opencode")
    (version %opencode-version)
    (source
     %opencode-source)
    (build-system bun-build-system)
    ;; The Bun source-bootstrap chain is currently verified for x86_64 only.
    (supported-systems '("x86_64-linux"))
    (arguments
     (list
      #:strip-binaries? #f
      #:phases
      #~(begin
          (use-modules (ice-9 popen)
                       (ice-9 rdelim))
          (modify-phases %standard-phases
            (add-after 'unpack 'use-packaged-bun
              (lambda _
                ;; packageManager pins upstream's development toolchain.
                ;; Guix uses its source-bootstrapped runtime and checks its
                ;; compatibility with the compiled service smoke test below.
                ;; https://github.com/anomalyco/opencode/blob/v2.5.1/package.json
                (substitute* "packages/script/src/index.ts"
                  (("const expectedBunVersionRange = .*")
                   "const expectedBunVersionRange = \"^1.3.14\"
"))))
            (add-after 'use-packaged-bun 'use-current-bun-template
              (lambda _
                ;; A platform-qualified target selects Bun's prebuilt
                ;; compiler artifact from node_modules.  Compile against the
                ;; current, source-built Guix Bun runtime instead.  That Bun
                ;; carries the Guix interpreter and link-time RUNPATH into the
                ;; compiled OpenCode executable, so the upstream smoke test is
                ;; valid without an explicit loader wrapper.
                (substitute* "packages/cli/script/build.ts"
                  ;; Use the upstream fallback for platforms without a
                  ;; source-built Iroh binding. Avoid embedding the npm binary.
                  (("item.os === \"darwin\" && item.arch === \"x64\"")
                   "true")
                  ;; With Bun 1.3.14, precompiled bytecode crashes during the
                  ;; MCP WebSocket handshake in the service smoke test.
                  (("bytecode: true") "bytecode: false")
                  ;; Bun 1.3.14 exports these constructors from its ws module.
                  (("createWebSocketStream, extension, Receiver, Sender, subprotocol, WebSocket, WebSocketServer")
                   "createWebSocketStream, Receiver, Sender, WebSocket, WebSocketServer")
                  (("target: target.replace\\(binary, .*CompileTarget,")
                   "// target omitted: use the current Bun runtime"))))
            (add-after 'use-current-bun-template 'use-guix-ripgrep
              (lambda* (#:key inputs #:allow-other-keys)
                ;; Upstream first searches PATH and otherwise downloads a
                ;; prebuilt ripgrep release at run time.  Embed the Guix store
                ;; path so neither a wrapper nor a network fallback is needed.
                (let ((rg (search-input-file inputs "/bin/rg")))
                  (substitute* "packages/core/src/ripgrep/binary.ts"
                    (("const system = yield\\* Effect\\.sync\\(.*which.*\\)")
                     (string-append "const system = \"" rg "\""))))))
            (add-after 'link-bun-workspaces 'build-native-dependencies
              (lambda _
                (copy-file #$(file-append (make-opencode-pty %opencode-source)
                                          "/bin/opencode-pty")
                           "node_modules/@opencode/pty-linux-x64-gnu/bin/opencode-pty")
                (copy-file #$(file-append node-ffi-rs-native "/lib/ffi-rs.linux-x64-gnu.node")
                           "node_modules/@yuuang/ffi-rs-linux-x64-gnu/ffi-rs.linux-x64-gnu.node")
                (with-directory-excursion "node_modules/@parcel/watcher"
                  (invoke "node"
                          #$(file-append node "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                          "rebuild" (string-append "--nodedir=" #$node))
                  (copy-file "build/Release/watcher.node" "../watcher-linux-x64-glibc/watcher.node"))
                ;; wasm-bindgen generates the loader and Wasm as a matched pair.
                ;; Resolve the module inside Bun's virtual filesystem at runtime.
                (with-directory-excursion "node_modules/@silvia-odwyer/photon-node"
                  (for-each (lambda (file)
                              (copy-file (string-append #$photon-wasm "/" file) file))
                            '("photon_rs.js" "photon_rs_bg.wasm"))
                  (make-file-writable "photon_rs.js")
                  (substitute* "photon_rs.js"
                    (("const wasmPath = ") "const wasmPath = globalThis.__OPENCODE_PHOTON_WASM_PATH || ")))
                (copy-file #$(file-append opentui-library "/lib/libopentui.so")
                           "node_modules/@opentui/core-linux-x64/libopentui.so")
                (copy-file #$(file-append opencode-fff "/lib/libfff_c.so")
                           "node_modules/@ff-labs/fff-bin-linux-x64-gnu/libfff_c.so")
                (with-directory-excursion "node_modules/bun-pty"
                  (copy-file #$(file-append bun-pty-library "/lib/librust_pty.so")
                             "rust-pty/target/release/librust_pty.so")
                  ;; This Linux build targets glibc. Bun otherwise embeds the
                  ;; musl fallback as a second, unreachable file import.
                  (substitute* "src/terminal.ts"
                    (("const embeddedMuslPath = require.*") "const embeddedMuslPath = undefined;\n")))
                (with-directory-excursion "node_modules/web-tree-sitter"
                  (for-each (lambda (file)
                              (copy-file (string-append #$opencode-tree-sitter-wasm "/" file) file))
                            '("tree-sitter.wasm" "tree-sitter.js" "tree-sitter.cjs")))
                (with-directory-excursion "node_modules/@opentui/core"
                  (for-each (lambda (file)
                              (copy-file (string-append #$opencode-tree-sitter-wasm "/" (basename file))
                                         file))
                            (find-files "assets" "\\.wasm$"))
                  ;; The published worker inlines the JS loader. Rebundle it
                  ;; against the loader generated alongside our Wasm runtime.
                  (invoke "tar" "xf" #$(package-source opentui-library)
                          "--strip-components=3" "opentui-0.9.13/packages/core/src")
                  (invoke "bun" "build" "src/lib/tree-sitter/parser.worker.ts"
                          "--target=node" "--external=*.wasm" "--outfile=parser.worker.js"))))
            (add-after 'build-native-dependencies 'prepare-web-dependencies
              (lambda _
                (define (inline-wasm file . loaders)
                  (apply invoke "python3"
                         #$(local-file (search-path %load-path
                                        "roquix/packages/opencode/replace-inline-wasm.py"))
                         file loaders))
                (with-directory-excursion "node_modules"
                  (patch-shebang (canonicalize-path ".bin/vite"))
                  (with-directory-excursion "ghostty-web"
                    (let ((wasm #$(file-append opencode-ghostty-web-wasm "/ghostty-vt.wasm")))
                      (for-each make-file-writable
                                (find-files "." (lambda (file stat)
                                                  (eq? (stat:type stat) 'regular))))
                      (copy-file wasm "ghostty-vt.wasm")
                      (copy-file wasm "dist/ghostty-vt.wasm")
                      (inline-wasm wasm "dist/ghostty-web.js" "dist/ghostty-web.umd.cjs")))
                  (with-directory-excursion "@pierre/highlights/dist"
                    (copy-file #$(file-append pierre-highlights-wasm "/share/highlights/highlights.wasm")
                               "highlights.wasm")
                    (inline-wasm "highlights.wasm" "highlights.wasm.mjs"
                                 "../../diffs/dist/worker/worker-portable.js"))
                  (inline-wasm #$(file-append shiki-oniguruma-wasm "/onig.wasm")
                               "@shikijs/engine-oniguruma/dist/wasm-inlined.mjs"
                               "@pierre/diffs/dist/worker/worker-portable.js")
                  (for-each (lambda (name source)
                              (let ((dir (string-append "@betteroffice/" name)))
                                (delete-file-recursively dir)
                                (copy-recursively (string-append source "/npm/" name) dir)))
                            '("docx" "pptx" "xlsx")
                            (list #$opencode-docx #$opencode-pptx-xlsx #$opencode-pptx-xlsx)))))
            (replace 'build
              (lambda* (#:key inputs #:allow-other-keys)
                (let ((bun (string-append (assoc-ref inputs "bun") "/bin/bun")))
                  (setenv "OPENCODE_VERSION"
                          #$%opencode-version)
                  (setenv "OPENCODE_CHANNEL" "latest")
                  (setenv "OPENCODE_DISABLE_MODELS_FETCH" "1")
                  (with-directory-excursion "packages/cli"
                    (invoke bun "--bun" "./script/build.ts" "--single"
                            "--skip-install" "--skip-ripgrep")
                    (invoke bun "--bun" "./script/schema.ts" "cli.json")
                    (invoke bun "--bun" "../schema/script/config-schema.ts"
                            "schema.json")))))
            (replace 'check
              (lambda* (#:key inputs tests? #:allow-other-keys)
                (when tests?
                  (setenv "SHELL"
                          (search-input-file inputs "/bin/sh"))
                  (invoke (search-input-file inputs "/bin/bun")
                          "packages/cli/script/service-smoke.ts"))))
            (replace 'install
              (lambda* (#:key outputs #:allow-other-keys)
                (let* ((out (assoc-ref outputs "out"))
                       (bin (string-append out "/bin"))
                       (program (string-append bin "/opencode"))
                       (built (car (find-files "packages/cli/dist"
                                               (lambda (file stat)
                                                 (and (eq? 'regular
                                                           (stat:type stat))
                                                      (string-suffix?
                                                       "/bin/opencode" file)))))))
                  (mkdir-p bin)
                  (install-file built bin)
                  (chmod program #o555)
                  (install-file "packages/cli/schema.json"
                                (string-append out "/share/opencode"))
                  (install-file "packages/cli/cli.json"
                                (string-append out "/share/opencode")))))
            (add-after 'install 'install-completions
              (lambda* (#:key outputs #:allow-other-keys)
                (let* ((out (assoc-ref outputs "out"))
                       (program (string-append out "/bin/opencode"))
                       (bash-dir (string-append out
                                  "/share/bash-completion/completions"))
                       (zsh-dir (string-append out "/share/zsh/site-functions")))
                  (mkdir-p bash-dir)
                  (mkdir-p zsh-dir)
                  (call-with-output-file (string-append bash-dir "/opencode")
                    (lambda (port)
                      (let ((input (open-pipe* OPEN_READ program
                                               "--completions" "bash")))
                        (dump-port input port)
                        (unless (zero? (close-pipe input))
                          (error "failed to generate bash completion")))))
                  (call-with-output-file (string-append zsh-dir "/_opencode")
                    (lambda (port)
                      (let ((input (open-pipe* OPEN_READ program
                                               "--completions" "zsh")))
                        (dump-port input port)
                        (unless (zero? (close-pipe input))
                          (error "failed to generate zsh completion"))))))))
            (add-after 'install-completions 'check-version
              (lambda* (#:key outputs #:allow-other-keys)
                (let ((home (string-append (getcwd) "/.check-home"))
                      (program (string-append (assoc-ref outputs "out")
                                              "/bin/opencode")))
                  (mkdir-p home)
                  (setenv "HOME" home)
                  (for-each (lambda (name)
                              (setenv name home))
                            '("XDG_CACHE_HOME" "XDG_CONFIG_HOME"
                              "XDG_DATA_HOME" "XDG_STATE_HOME"))
                  (setenv "OPENCODE_DISABLE_MODELS_FETCH" "1")
                  (with-directory-excursion home
                    (let* ((port (open-pipe* OPEN_READ program "--version"))
                           (actual (read-line port))
                           (status (close-pipe port)))
                      (unless (and (zero? status)
                                   (string=? actual
                                             (string-append "opencode v"
                                                            #$%opencode-version)))
                        (error "unexpected OpenCode version" actual)))))))))))
    (native-inputs
     (modify-inputs (node-inputs 'opencode
                                 #:lockfile "bun.lock"
                                 #:manager #~(list "bun" #$(local-file
                                     (search-path %load-path "roquix/packages/opencode/install-dependencies.ts")))
                                 #:install-flags '("--linker" "hoisted"))
       (prepend node python)))
    (inputs (list icu4c ripgrep))
    (home-page "https://opencode.ai/")
    (synopsis "Open source coding agent")
    (description
     "OpenCode is an open source coding agent for the terminal.  This package
builds the CLI, terminal interface, embedded web interface, and configuration
schema from the upstream source.")
    (license license:expat)))
