(define-module (roquix packages paseo)
  #:use-module (guix packages)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (roquix build-system wasm)
  #:use-module (roquix build-system node)
  #:use-module (roquix packages sherpa-onnx)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages machine-learning)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages libevent)
  #:use-module (gnu packages node)
  #:use-module (gnu packages python)
  #:use-module (nongnu packages electron))

(define paseo-version "0.21.2")

(define paseo-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/getpaseo/paseo/tar.gz/refs/tags/v"
                        paseo-version))
    (file-name (string-append "paseo-" paseo-version ".tar.gz"))
    (patches
     (list (local-file
            (canonicalize-path
             (search-path %load-path "roquix/packages/paseo/external-claude-sdk.patch")))))
    (sha256 (base32 "08yl190xmhqv2iwq4hgr9s5bnwd0m3z198866ldyybd4l4qr63ps"))))

(define electron-for-paseo
  (package
    (inherit electron-41)
    (version "44.12.2")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri (string-append
             "https://github.com/electron/electron/releases/download/v"
             version "/electron-v" version "-linux-x64.zip"))
       (sha256
        (base32 "0dlrviky4r39b2f10zavxnz5ckw04f0650866bhdv58wgapg7l2c"))))))

(define-public paseo
  (package
    (name "paseo")
    (version paseo-version)
    (source paseo-source)
    (build-system node-emscripten-build-system)
    (supported-systems '("x86_64-linux"))
    (native-inputs (modify-inputs (node-inputs 'paseo)
                     (prepend cmake-minimal python libuv)))
    (inputs (list node electron-for-paseo bash-minimal))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (add-before 'install-node-inputs 'prepare-workspace
            (lambda _
              (setenv "HOME" (getcwd))
              (setenv "CI" "1")
              (setenv "EXPO_NO_TELEMETRY" "1")
              (setenv "EXPO_OFFLINE" "1")
              (setenv "NODE_OPTIONS" "--max-old-space-size=6144")
              (invoke "node"
                      #$(local-file
                         (canonicalize-path
                          (search-path %load-path
                                       "roquix/packages/paseo/prepare-lock.cjs"))))))
          (add-after 'install-node-inputs 'build-speech-addon
            (lambda _
              (mkdir "sherpa-source")
              (invoke "tar" "xf" #$(package-source sherpa-onnx) "--strip-components=1"
                      "-C" "sherpa-source")
              (setenv "SHERPA_ONNX_INSTALL_DIR" #$sherpa-onnx)
              (invoke "cmake" "-S" "sherpa-source/scripts/node-addon-api"
                      "-B" "sherpa-build" "-DCMAKE_BUILD_TYPE=Release"
                      (string-append "-DCMAKE_JS_INC=" #$node "/include/node")
                      (string-append "-DCMAKE_SHARED_LINKER_FLAGS=-L" #$onnxruntime "/lib"))
              (invoke "cmake" "--build" "sherpa-build")
              (copy-file "sherpa-build/sherpa-onnx.node"
                         "node_modules/sherpa-onnx-linux-x64/sherpa-onnx.node")))
          (replace 'build
            (lambda _
              (with-directory-excursion "packages/react-native-enriched-markdown"
                ;; This Emscripten release already uses ordinary ArrayBuffers.
                (substitute* "cpp/wasm/build.sh" ((".*-s GROWABLE_ARRAYBUFFERS=0.*") ""))
                (invoke #$(file-append bash-minimal "/bin/bash") "cpp/wasm/build.sh")
                (copy-file "src/web/wasm/md4c.js" "lib/module/web/wasm/md4c.js"))
              (invoke "npm" "run" "postinstall")
              (invoke "node"
                      #+(file-append node "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                      "rebuild" (string-append "--nodedir=" #$node)
                      "--directory=packages/server/node_modules/node-pty")
              ;; Emit the server without the external SDK's proprietary type
              ;; declarations. The other workspaces keep their type checks.
              (substitute* "packages/server/package.json"
                (("tsc -p tsconfig\\.(server|scripts)" command)
                 (string-append "tsc --noCheck" (substring command 3))))
              (for-each (lambda (workspace)
                          (invoke "npm" "run" "build"
                                  (string-append "--workspace=@getpaseo/" workspace)))
                        '("client" "highlight" "plugin" "server" "cli"
                          "expo-two-way-audio"))
              ;; The workspaces above cover build:app-deps.  Re-running it
              ;; through concurrently would require /bin/sh in the build container.
              (substitute* "packages/app/package.json"
                (("npm --prefix ../.. run build:app-deps && expo export --platform web")
                 "expo export --platform web --max-workers 1"))
              (invoke "npm" "run" "build:daemon-web-ui")
              (with-directory-excursion "packages/app"
                (setenv "PASEO_WEB_PLATFORM" "electron")
                (invoke "npm" "exec" "--" "expo" "export" "--platform" "web"
                        "--max-workers" "1"))
              ;; Stock Electron uses the unpackaged resource paths. With the
              ;; bundled renderer, skip development-only worktree profiles
              ;; and React DevTools downloads.
              (substitute* "packages/desktop/src/main.ts"
                (("if \\(!app.isPackaged\\) \\{")
                 "if (!app.isPackaged && DEV_SERVER_URL !== \"paseo://app/\") {"))
              (invoke "npm" "run" "build:main" "--workspace=@getpaseo/desktop")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node" "packages/cli/dist/index.js" "--version")
                (with-directory-excursion "packages/server"
                  (invoke "node" "-e" "require('node-pty'); require('sherpa-onnx-node')")))))
          (replace 'install
            (lambda _
              (let ((root (string-append #$output "/lib/paseo"))
                    (bin (string-append #$output "/bin")))
                (mkdir-p root)
                (mkdir-p bin)
                ;; Runtime calls relative to process.cwd() inspect the user's
                ;; project. Keep that separate from Paseo's module graph.
                (substitute* "scripts/trace-daemon.mjs"
                  (("processCwd: canonicalRepoRoot") "processCwd: '/var/empty'"))
                (for-each delete-file-recursively (list ".agents" ".claude"))
                (setenv "PASEO_TRACE_DESKTOP" "1")
                (call-with-output-file "runtime-files"
                  (lambda (port)
                    (with-output-to-port port
                      (lambda () (invoke "node" "scripts/trace-daemon.mjs")))))
                (invoke "tar" "--no-recursion" "-cf" "runtime.tar" "-T" "runtime-files")
                (invoke "tar" "xf" "runtime.tar" "-C" root)
                (copy-file "package.json" (string-append root "/package.json"))
                (for-each
                 (lambda (dir)
                   (copy-recursively dir (string-append root "/" dir)))
                 '("packages/app/dist" "packages/server/dist/server/web-ui"
                   "packages/server/dist/server/terminal-worker"))
                (define (launcher name body)
                  (let ((file (string-append bin "/" name)))
                    (call-with-output-file file
                      (lambda (port)
                        (format port "#!~a~%~a \"$@\"~%"
                                #$(file-append bash-minimal "/bin/sh") body)))
                    (chmod file #o555)))
                (launcher "paseo"
                          (string-append "exec " #$(file-append node "/bin/node")
                                         " " root "/packages/cli/dist/index.js"))
                (launcher "paseo-desktop"
                          (string-append "export EXPO_DEV_URL=paseo://app/\nexec "
                                         #$(file-append electron-for-paseo "/bin/electron")
                                         " " root "/packages/desktop"))
                (let ((apps (string-append #$output "/share/applications")))
                  (mkdir-p apps)
                  (call-with-output-file (string-append apps "/Paseo.desktop")
                    (lambda (port)
                      (format port "[Desktop Entry]~%Type=Application~%Name=Paseo~%Exec=~a/paseo-desktop %U~%Icon=~a/packages/desktop/assets/icon.png~%StartupWMClass=Paseo~%Categories=Development;~%MimeType=x-scheme-handler/paseo;~%" bin root))))))))))
    (home-page "https://github.com/getpaseo/paseo")
    (synopsis "Manage coding agents from desktop and mobile clients")
    (description "Paseo provides a desktop interface, command-line client and
local daemon for managing coding agents across projects and Git worktrees.")
    (license license:asl2.0)))
