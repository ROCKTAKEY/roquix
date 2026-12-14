(define-module (roquix packages hermes)
  #:use-module (roquix build-system node)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix modules)
  #:use-module (guix download)
  #:use-module (guix utils)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages curl)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages guile)
  #:use-module (gnu packages gnupg)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages xorg)
  #:use-module (gnu packages node)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages python)
  #:use-module (gnu packages ssh)
  #:use-module (gnu packages version-control)
  #:use-module (nongnu packages electron)
  #:use-module (roquix packages npm-registry)
  #:use-module (roquix packages npm-origins)
  #:use-module (roquix packages npm)
  #:use-module (roquix packages node-xyz)
  #:use-module (roquix packages node-wasm)
  #:use-module ((roquix packages wasm) #:select (pierre-highlights-wasm))
  #:use-module (roquix packages node-sources)
  #:use-module (roquix packages hermes python))

(define %hermes-version
  "1.0.3")

(define %hermes-source
  (origin
    (method url-fetch)
    (uri (string-append
          "https://codeload.github.com/NousResearch/hermes-agent/tar.gz/refs/tags/v"
          %hermes-version))
    (file-name (string-append "hermes-" %hermes-version ".tar.gz"))
    (sha256 (base32 "0swqc80mmycsz689qjv35p5ijvc1fynl3wia9cc6zrmxppmc7iln"))))

(define (hermes-file name)
  (local-file (canonicalize-path (search-path %load-path
                                              (string-append
                                               "roquix/packages/hermes/" name)))))

(define (hermes-node-overrides)
  (list (cons "https://registry.npmjs.org/node-pty/-/node-pty-1.1.0.tgz"
              hermes-npm-node-pty-1.1.0)
        ;; Preserve the loaders until sanitize-node-sources replaces their
        ;; embedded modules with markers for the source-built lexer.
        (cons (npm-archive-url "es-module-lexer" "2.3.2")
              (list npm-es-module-lexer@2.3.2))))

(define (hermes-node-inputs)
  (node-inputs 'hermes
               #:overrides (hermes-node-overrides)
               #:manager #~(list #$(file-append (@ (roquix packages pnpm) pnpm) "/bin/pnpm"))
               #:install-flags #~'("--config.node-linker=hoisted")
               #:workspaces '("." "./apps/desktop" "./apps/shared" "./ui-tui"
                              "./ui-tui/packages/hermes-ink" "./web")))

(define hermes-hash-installer
  (cadar (node-inputs 'hermes-hash
                      #:label "node-install-hashes"
                      #:directory "node_modules/hermes-source-hashes"
                      #:lockfile "package-lock.json")))

(define (sanitize-hermes-dependencies)
  (with-extensions (list guile-gcrypt)
    (with-imported-modules
        (source-module-closure '((roquix build hermes node-sources))
                               #:select? (lambda (name) (memq (car name) '(guix roquix))))
      #~(let ((built? #$(node-built-file? 'hermes #:overrides (hermes-node-overrides))))
          (for-each
           (lambda (directory)
             (when (file-exists? directory)
               ((@ (roquix build hermes node-sources) sanitize-node-sources) directory built?)))
           '("node_modules" "apps/desktop/node_modules" "apps/shared/node_modules"
             "ui-tui/node_modules" "ui-tui/packages/hermes-ink/node_modules"
             "web/node_modules"))))))

(define %prepare-node-tools
  #~(begin
      ;; Shiki's core exports are used with the JavaScript regex engine.
      (for-each
        (lambda (file)
          (call-with-output-file file
            (lambda (port) (display "export * from '@shikijs/core';\n" port))))
        (find-files "node_modules" "^core-unwasm\\.mjs$"))
      (mkdir-p "node_modules/hermes-source-hashes")
      (copy-file #$(hermes-file "js-hashes.cjs") "node_modules/hermes-source-hashes/index.cjs")
      (call-with-output-file "node_modules/hermes-source-hashes/package.json"
        (lambda (port) (display "{\"name\":\"hermes-source-hashes\",\"main\":\"index.cjs\",\"dependencies\":{\"xxhashjs\":\"0.2.2\",\"js-md4\":\"0.3.2\"}}" port)))
      (invoke #$(file-append hermes-hash-installer "/libexec/install"))
      (invoke "node" "node_modules/hermes-source-hashes/index.cjs")
      (install-source-wasm "." #$es-module-lexer-wasm
                           #$(file-append pierre-highlights-wasm "/share/highlights/highlights.wasm"))
      ;; The selected Node supplies WebSocket; no older-runtime fallback is needed.
      (substitute* "ui-tui/src/gatewayClient.ts"
        (("import [{] WebSocket as UndiciWebSocket [}] from 'undici'")
         "const UndiciWebSocket = globalThis.WebSocket"))))

(define-public hermes
  (package
    (name "hermes")
    (version %hermes-version)
    (source
     %hermes-source)
    (build-system gnu-build-system)
    (arguments
     (list
      #:modules '((guix build gnu-build-system)
                  (guix build utils)
                  (roquix build hermes staging)
                  (roquix build hermes check))
      #:imported-modules `(,@%default-gnu-imported-modules
                           (roquix build hermes staging) (roquix build hermes check)
                           (guix base64) (guix build union) (guix build syscalls))
      #:strip-binaries? #f
      #:phases
      (with-extensions (list guile-json-4)
        #~(modify-phases %standard-phases
          (delete 'configure)
          (delete 'build)
          (delete 'check)
          (replace 'install
            (lambda* (#:key inputs #:allow-other-keys)
              (install-cli-layout #$output
                                  #$(file-append hermes-python "/bin/python3")
                                  #$version)
              (install-python-dependencies
               (string-append #$output "/lib/hermes/site-packages")
               (list #$@hermes-python-dependencies))
              (for-each (lambda (command)
                          (patch-shebang (string-append #$output "/bin/" command)
                                         (list #$(file-append bash-minimal "/bin")))
                          (wrap-program (string-append #$output "/bin/" command)
                            `("HERMES_DISABLE_LAZY_INSTALLS" = ("1"))
                            `("HERMES_PYTHON" =
                              (#$(file-append hermes-python "/bin/python3")))
                            `("HERMES_INSTALL_ROOT" =
                              (,(string-append #$output "/lib/hermes/source")))
                            `("HERMES_TUI_DIR" =
                              (#$(file-append hermes-frontends "/tui")))
                            `("HERMES_WEBAPP_DIST" =
                              (#$(file-append hermes-frontends "/webapp")))
                            `("HERMES_WEB_DIST" =
                              (#$(file-append hermes-frontends "/web")))
                            `("PATH" prefix
                              (,(string-append #$git-minimal "/bin")
                               ,(string-append #$coreutils-minimal "/bin")
                               ,(string-append #$node-latest "/bin")))
                            `("SSL_CERT_FILE" =
                              (#$(file-append nss-certs-for-test
                                  "/etc/ssl/certs/ca-certificates.crt")))))
                        (assemble-cli #$output
                          #$(file-append hermes-python "/bin/python3")))))
          (add-after 'install 'check-installed
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (check-cli (string-append #$output "/bin/hermes")
                           #$(file-append hermes-python "/bin/python3")
                           #$(file-append curl "/bin/curl")
                           #$version))))))))
    (native-inputs (list (list "hermes-python" hermes-python)))
    (inputs (list (list "hermes-python" hermes-python)
                  (list "hermes-frontends" hermes-frontends)
                  (list "bash-minimal" bash-minimal)
                  (list "coreutils-minimal" coreutils-minimal)
                  (list "git-minimal" git-minimal)
                  (list "node" node-latest)
                  (list "glibc" glibc)
                  (list "zlib" zlib)
                  (list "gcc:lib" gcc "lib")
                  (list "nss-certs-for-test" nss-certs-for-test)))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/NousResearch/hermes-agent")
    (synopsis "AI agent with command-line and gateway interfaces")
    (description
     "Hermes is an AI agent with tool use, persistent sessions, skills,
and a gateway for desktop and remote clients.")
    ;; CVE-2026-14617 identifies Hermes Agent as nousresearch:hermes-agent.
    ;; The product name "hermes" also matches Meta's JavaScript engine.
    (properties '((cpe-vendor . "nousresearch")
                  (cpe-name . "hermes-agent")))
    (license license:expat)))

(define hermes-frontends
  (package
    (inherit hermes)
    (build-system node-lock-build-system)
    (name "hermes-frontends")
    (arguments
     (list
      #:node node-latest
      #:modules '((roquix build node-lock-build-system)
                  (guix build utils)
                  (roquix build hermes staging))
      #:imported-modules `(,@%node-lock-build-system-modules
                           (roquix build hermes staging) (guix base64) (guix build union))
      #:phases
      (with-extensions (list guile-json-4)
        #~(modify-phases %standard-phases
          (add-after 'install-node-inputs 'prepare-dependencies
            (lambda _
              #$(sanitize-hermes-dependencies)
              #$%prepare-node-tools))
          (replace 'build
            (lambda _
              (substitute* "web/vite.config.ts"
                (("preset.rolldown.filter.code =")
                 "(preset.rolldown.filter ??= {}).code ="))
              (invoke "node"
                      "scripts/build/tui.mjs"
                      "--source"
                      (getcwd)
                      "--out"
                      (string-append (getcwd) "/.build/tui"))
              (invoke "node"
                      "scripts/build/web.mjs"
                      "--source"
                      (getcwd)
                      "--out"
                      (string-append (getcwd) "/.build/web")
                      "--icons"
                      (getcwd))
              (invoke "node" "scripts/build/webapp.mjs"
                      "--source" (getcwd)
                      "--out" (string-append (getcwd) "/.build/webapp"))))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node" "--check" ".build/tui/dist/entry.js"))))
          (replace 'install
            (lambda _
              (copy-recursively ".build/tui"
                                (string-append #$output "/tui"))
              (copy-recursively ".build/webapp"
                                (string-append #$output "/webapp"))
              (copy-recursively ".build/web"
                                (string-append #$output "/web"))))))))
    (native-inputs (cons (list "python" python) (hermes-node-inputs)))
    (inputs '())
    (synopsis "Terminal and web interfaces for Hermes")))

(define hermes-electron
  (package
    (inherit electron-41)
    (version "44.10.2")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri
        "https://github.com/electron/electron/releases/download/v44.10.2/electron-v44.10.2-linux-x64.zip")
       (sha256
        (base32 "1jpx807hy9bkscxsx8r7bbsn25s253bn63x8hk38crqxr2fk3yfj"))))))

(define (make-hermes-desktop light?)
  (package
    (inherit hermes)
    (build-system node-lock-build-system)
    (name (if light? "hermes-desktop-light" "hermes-desktop"))
    ;; Light connects to a remote gateway without installing the agent.
    (properties
     (let ((properties (package-properties hermes)))
       (if light?
           (filter (lambda (entry)
                     (not (memq (car entry) '(cpe-vendor cpe-name))))
                   properties)
           properties)))
    (arguments
     (list
      #:node node-latest
      #:modules '((roquix build node-lock-build-system)
                  (guix build utils)
                  (roquix build hermes staging))
      #:imported-modules `(,@%node-lock-build-system-modules
                           (roquix build hermes staging) (guix base64) (guix build union))
      #:phases
      (with-extensions (list guile-json-4)
        #~(modify-phases %standard-phases
          (delete 'strip)
          (add-after 'install-node-inputs 'prepare-dependencies
            (lambda* (#:key inputs #:allow-other-keys)
              (setenv "HOME"
                      (string-append (getcwd) "/home"))
              (mkdir-p (getenv "HOME"))
              (setenv "NODE_OPTIONS" "--max-old-space-size=8192")
              (setenv "CC" (which "gcc"))
              ;; The upstream Light stamp classifies the artifact, but its
              ;; source resolver and onboarding still offer local installation.
              (when #$light?
                (invoke "patch" "-p1" "-i"
                        #$(hermes-file "light-remote-only.patch")))
              #$(sanitize-hermes-dependencies)
              #$%prepare-node-tools
              (prepare-desktop #$%hermes-version
                               #$(if light? "light" "bootstrap"))))
          (replace 'build
            (lambda _
              (invoke "node"
                      "apps/desktop/scripts/stage-native-deps.mjs"
                      "--source"
                      (getcwd)
                      "--out"
                      "apps/desktop/build/native-deps"
                      "--platform"
                      "linux"
                      "--arch"
                      "x64")
              (invoke "node"
                      "scripts/build/desktop.mjs"
                      "--source"
                      (getcwd)
                      "--out"
                      "apps/desktop/dist"
                      "--icons"
                      (getcwd)
                      "--stamp"
                      "install-stamp.json"
                      "--native-deps"
                      "apps/desktop/build/native-deps"
                      "--platform"
                      "linux")))
          (delete 'check)
          (replace 'install
            (lambda _
              (let* ((command #$(if light? "hermes-desktop-light"
                                    "hermes-desktop"))
                     (app (string-append #$output "/share/" command))
                     (bin (string-append #$output "/bin/" command))
                     (icon (string-append #$output "/share/pixmaps/" command
                                          ".png")))
                (mkdir-p app)
                (copy-recursively "apps/desktop/dist"
                                  (string-append app "/dist"))
                (copy-file "apps/desktop/package.json"
                           (string-append app "/package.json"))
                (copy-file "install-stamp.json"
                           (string-append app "/install-stamp.json"))
                (copy-recursively "apps/desktop/assets"
                                  (string-append app "/assets"))
                (substitute* (string-append app "/dist/electron-main.mjs")
                  (("process.resourcesPath")
                   (format #f "~s" app)))
                (mkdir-p (dirname bin))
                (call-with-output-file bin
                  (lambda (port)
                    (format port
                            (string-append "#!~a/bin/bash~%"
                                           "exec ~a/bin/electron ~s \"$@\"~%")
                            #$bash-minimal
                            #$hermes-electron app)))
                (chmod bin #o755)
                (apply wrap-program bin
                       (append (if #$light?
                                   '()
                                   `(("HERMES_DESKTOP_HERMES" =
                                      (#$(if light? ""
                                             (file-append hermes "/bin/hermes"))))))
                               `(("PATH" prefix
                                  (#$(file-append git-minimal "/bin")
                                   #$(file-append openssh "/bin")
                                   #$(file-append xdg-utils "/bin")
                                   #$(file-append desktop-file-utils "/bin")))
                                 ("HERMES_DESKTOP_APP_NAME" =
                                  (#$(if light? "Hermes Light" "Hermes")))
                                 ("FONTCONFIG_FILE" =
                                  (#$(file-append fontconfig
                                                  "/etc/fonts/fonts.conf")))
                                 ("FONTCONFIG_PATH" =
                                  (#$(file-append fontconfig "/etc/fonts")))
                                 ("GDK_PIXBUF_MODULE_FILE" =
                                  (#$(file-append gtk+
                                      "/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache")))
                                 ("GSETTINGS_SCHEMA_DIR" =
                                  (#$(file-append gtk+
                                                  "/share/glib-2.0/schemas")))
                                 ("XDG_DATA_DIRS" prefix
                                  (#$(file-append shared-mime-info "/share"))))))
                (mkdir-p (dirname icon))
                (copy-file "apps/desktop/assets/icon.png" icon)
                (make-desktop-entry-file
                 (string-append #$output "/share/applications/" command ".desktop")
                 #:name #$(if light? "Hermes Light" "Hermes")
                 #:exec (string-append bin " %U")
                 #:icon icon
                 #:startup-w-m-class #$(if light? "hermes-light" "hermes")
                 #:terminal #f
                 #:categories '("Development")))))))))

    (native-inputs (cons*
                         (list "python" python)
                         (list "pkg-config" pkg-config)
                         (hermes-node-inputs)))
    (inputs (list (list "bash-minimal" bash-minimal)
                  (list "electron" hermes-electron)
                  (list "glibc" glibc)
                  (list "gcc:lib" gcc "lib")
                  (list "fontconfig-minimal" fontconfig)
                  (list "gtk+" gtk+)
                  (list "shared-mime-info" shared-mime-info)
                  (list "git-minimal" git-minimal)
                  (list "openssh" openssh)
                  (list "xdg-utils" xdg-utils)
                  (list "desktop-file-utils" desktop-file-utils)
                  (list "libx11" libx11)
                  (list "libxi" libxi)))
    (propagated-inputs (if light?
                           '()
                           (list hermes)))
    (synopsis (if light? "Remote client for Hermes Agent"
                  "Desktop interface for Hermes Agent"))
    (description (if light?
                  "Hermes Light connects to a remote Hermes gateway without
installing a local agent."
                  "Hermes Desktop provides a graphical interface to the packaged
Hermes agent and remote gateways."))))

(define-public hermes-desktop
  (make-hermes-desktop #f))

(define-public hermes-desktop-light
  (make-hermes-desktop #t))

(define %hermes-electron-headers
  (origin
    (method url-fetch)
    (uri
     "https://artifacts.electronjs.org/headers/dist/v44.10.2/node-v44.10.2-headers.tar.gz")
    (sha256 (base32 "10w3h5p4z9g36njf1ad6dxvig16jhwf0cn9wb92y6b1swsfm1rsc"))))

(define-public hermes-npm-node-pty-1.1.0
  (define addon
    (package
      (name "hermes-node-pty")
      (version "1.1.0")
      (source node-pty-source)
      (build-system gnu-build-system)
      (native-inputs (list node-latest python))
      (arguments
       (list #:tests? #f
             #:phases
             #~(modify-phases %standard-phases
                 (delete 'configure)
                 (replace 'build
                   (lambda _
                     (#$unpack-node-archive #$%hermes-electron-headers "electron-headers")
                     (#$unpack-node-archive #$(node-archive 'hermes "node-addon-api-7.1.1.tgz")
                                           "node_modules/node-addon-api")
                     (invoke "node" #$(file-append npm-12 "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                             "rebuild"
                             (string-append "--nodedir=" (getcwd) "/electron-headers")
                             "--build-from-source" "--runtime=electron" "--target=44.10.2")))
                 (add-after 'install 'install-node-pty-runtime #$install-node-pty-runtime)
                 (replace 'install
                   (lambda _
                     (install-file "build/Release/pty.node" #$output))))))
      (home-page "https://github.com/microsoft/node-pty")
      (synopsis "Native pseudo-terminal binding for Hermes Desktop")
      (description "This package builds node-pty for the Electron runtime used by Hermes Desktop.")
      (license license:expat)))
  (pack-npm-archive
   #:archive-name "node-pty-1.1.0.tgz"
   #:directory (file-append addon "/npm")
   #:built-files (list (file-append addon "/npm/build/Release/pty.node"))))
