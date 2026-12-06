(define-module (roquix packages bb)
  #:use-module (gcrypt base16)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages node)
  #:use-module (gnu packages python)
  #:use-module (gnu packages python-xyz)
  #:use-module (gnu packages libevent)
  #:use-module ((roquix packages node-wasm) #:select (shiki-oniguruma-wasm es-module-lexer-wasm))
  #:use-module (roquix packages bb wasm)
  #:use-module (roquix build-system node)
  #:use-module ((roquix packages npm-registry) #:select (npm-archive-url))
  #:use-module ((roquix packages pnpm) #:prefix roquix:)
  #:use-module (gnu packages version-control)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (nongnu packages electron))

(define bb-commit "a08e116566d1785bc04578a866df8a0359157dd4")

(define bb-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/get-bb/bb/tar.gz/" bb-commit))
    (patches (list (local-file (canonicalize-path
                                (search-path %load-path "roquix/packages/bb/exclude-claude-provider.patch")))))
    (file-name "bb-0.50.1.tar.gz")
    (sha256 (base32 "0317765csxxw65kn74vwkj9j3gdsj55qwj5ahdcx3zqncszhphzp"))))

(define bare-compat-napi
  (origin
    (method url-fetch)
    (uri (npm-archive-url "bare-compat-napi" "1.3.8"))
    (sha256 (base32 "07rqbl8rwaq2csv1b50jf7c6n7azgxzxgfcb16yl24vy2k7xz5gj"))))

(define pnpm-settings
  (local-file (canonicalize-path (search-path %load-path "roquix/packages/bb/pnpm-settings.py"))))

(define native-helper
  (local-file (canonicalize-path (search-path %load-path "roquix/packages/bb/native-inputs.py"))))

(define bb-electron
  (package
    (inherit electron-41)
    (version "44.10.2")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri (string-append "https://github.com/electron/electron/releases/download/v"
                           version "/electron-v" version "-linux-x64.zip"))
       (sha256 (base16-string->bytevector
                "d2f9319dc81d6786c684a80f63d728421761f55a27a3ae3bd373250f0f40fdca"))))))

(define-public bb
  (package
    (name "bb")
    (version "0.50.1")
    (source bb-source)
    (build-system node-lock-build-system)
    (supported-systems '("x86_64-linux"))
    (arguments
     (list #:node node-lts
           #:phases
           #~(modify-phases %standard-phases
               (delete 'patch-source-shebangs)
               (delete 'strip)
               (add-before 'install-node-inputs 'configure-pnpm
                 (lambda _
                   (setenv "HOME" (getcwd))
                   (invoke "python3" #+pnpm-settings)
                   (setenv "npm_config_manage_package_manager_versions" "false")
                   (setenv "CI" "true")
                   (call-with-values (lambda () (getrlimit 'nofile))
                     (lambda (soft hard) (setrlimit 'nofile hard hard)))
                   (setenv "RAYON_NUM_THREADS" "4")
                   (setenv "TOKIO_WORKER_THREADS" "4")
                   (setenv "pnpm_config_store_dir" (string-append (getcwd) "/store"))))
               (add-after 'install-node-inputs 'prepare-build
                 (lambda _
                   (invoke "python3" #+native-helper #+es-module-lexer-wasm #+bb-llhttp #+shiki-oniguruma-wasm #+bb-tsx-lexer #+bb-llhttp-6
                           "prepare-build" "node_modules")
                   ;; Upstream's JS declaration generator also supports hosts
                   ;; without the optional native TypeScript compiler.
                   (substitute* "packages/bb-app/scripts/build-public-sdk-dts.mjs"
                     (("const tempRoot = supportsNativeCompiler")
                      "const tempRoot = false"))
                   (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
                   (setenv "BB_DESKTOP_COMMIT" #$bb-commit)
                   (setenv "BB_DESKTOP_BUILD_DATE" "2026-11-18T19:02:35Z")))
               (replace 'build
                 (lambda _
                   (define (run directory task)
                     (with-directory-excursion directory (invoke "pnpm" "run" task)))
                   (run "apps/server" "generate:bb-official-marketplace")
                   (run "packages/plugin-build" "generate")
                   (run "packages/process-utils" "generate:profile-worker")
                   (run "plugins/bb-guide" "generate:api-index")
                   (run "packages/templates" "generate:plugin-scaffold")
                   (run "packages/templates" "generate:templates")
                   (for-each (lambda (dir) (run dir "build"))
                             '("packages/sdk" "packages/plugin-sdk" "packages/plugin-build"))
                   ;; The bundled-plugins workspace declares the release plugin set.
                   (invoke "pnpm" "--filter" "@bb/bundled-plugins^..." "run" "prepare:bundled")
                   ;; The release sources include the generated PNG icons. Vite
                   ;; consumes them directly, alongside the other static assets.
                   (with-directory-excursion "apps/app"
                     (invoke "pnpm" "exec" "vite" "build" "--logLevel" "warn")
                     (invoke "node" "../../scripts/precompress-app-dist.mjs" "dist"))
                   (for-each (lambda (dir) (run dir "build"))
                             '("apps/cli" "apps/server" "packages/bundled-plugins"
                               "apps/host-daemon" "packages/bb-app" "apps/desktop"))))
               (replace 'check
                 (lambda _
                   (invoke "node" "--check" "apps/desktop/dist/main.js")
                   (invoke "node" "--check" "packages/bb-app/dist/bb-app.js")))
               (replace 'install
                 (lambda* (#:key inputs #:allow-other-keys)
                   (define lib (string-append #$output "/lib/bb"))
                   (define electron #$(file-append bb-electron "/share/electron"))
                   (define app (string-append lib "/resources/app"))
                   (define runtime (string-append app "/runtime"))
                   (define bb-app (string-append runtime "/packages/bb-app"))
                   ;; Keep pnpm's relative workspace links when installing the
                   ;; production dependencies selected by the release lockfile.
                   (mkdir-p (string-append app "/node_modules"))
                   (mkdir "production")
                   (with-directory-excursion "production"
                     (invoke "tar" "xf" #$bb-source "--strip-components=1")
                     (invoke "python3" #+pnpm-settings)
                     (invoke (search-input-file inputs "/libexec/install") "pnpm" "--filter" "bb-app" "install" "--offline"
                             "--prod" "--ignore-scripts" "--frozen-lockfile")
                     ;; pnpm also links every development workspace into its
                     ;; hoisted lookup directory, outside the runtime closure.
                     (for-each
                      (lambda (link)
                        (when (and (eq? 'symlink (stat:type (lstat link)))
                                   (not (string-prefix?
                                         (string-append (getcwd) "/node_modules/")
                                         (canonicalize-path link))))
                          (delete-file link)))
                      (find-files "node_modules/.pnpm/node_modules" ".*"
                                  #:directories? #t))
                     (delete-file "node_modules/.modules.yaml")
                     (delete-file "node_modules/.pnpm-workspace-state-v1.json")
                     (delete-file "node_modules/.pnpm/lock.yaml")
                     (for-each (lambda (file)
                                 (substitute* file
                                   (((getcwd)) runtime)))
                               (append (find-files "node_modules" (lambda (file stat)
                                                  (string-suffix? "/.bin" (dirname file))))
                                       (find-files "packages/bb-app/node_modules/.bin")))
                     (invoke "python3" #+native-helper #+es-module-lexer-wasm #+bb-llhttp #+shiki-oniguruma-wasm #+bb-tsx-lexer #+bb-llhttp-6
                             "prepare" "node_modules")
                     (let* ((dev-modules (canonicalize-path "../node_modules/.pnpm/node_modules"))
                            (gyp (string-append dev-modules "/node-gyp/bin/node-gyp.js"))
                            (modules (canonicalize-path "packages/bb-app/node_modules")))
                       (with-directory-excursion (string-append modules "/node-pty")
                         (for-each (lambda (directory)
                                     (when (file-exists? directory)
                                       (delete-file-recursively directory)))
                                   '("prebuilds" "third_party/conpty")))
                       (setenv "CC" "gcc")
                       (setenv "NODE_PATH" dev-modules)
                       (for-each
                        (lambda (package-and-addon)
                          (with-directory-excursion (string-append modules "/" (car package-and-addon))
                            (invoke "node" gyp "rebuild" "--release" "--force_build=1"
                                    (string-append "--nodedir=" #$node-lts))
                            (let ((addon (string-append "build/Release/" (cadr package-and-addon))))
                              (rename-file addon "compiled.node")
                              (delete-file-recursively "build")
                              (mkdir-p "build/Release")
                              (rename-file "compiled.node" addon))))
                        '(("@parcel/watcher" "watcher.node") ("node-pty" "pty.node")
                          ("better-sqlite3" "better_sqlite3.node")))
                       (with-directory-excursion (string-append modules "/fs-native-extensions")
                         (mkdir-p "prebuilds/linux-x64")
                         (mkdir "compat")
                         (invoke "tar" "xf" #+bare-compat-napi "-C" "compat" "--strip-components=1")
                         (invoke "gcc" "-shared" "-fPIC" "-O2" "-DNAPI_VERSION=9"
                                 "-Icompat/include" (string-append "-I" #$node-lts "/include/node")
                                 "binding.c" "src/shared.c" "src/posix.c" "src/linux.c"
                                 "-o" "prebuilds/linux-x64/fs-native-extensions.node")
                         (delete-file-recursively "compat"))
                       (with-directory-excursion "packages/bb-app"
                         (invoke "node" "-e"
                                 "require('@parcel/watcher');require('node-pty');require('fs-native-extensions');new (require('better-sqlite3'))(':memory:').close()")))
                     (mkdir-p bb-app)
                     (invoke "cp" "-a" "node_modules" (string-append runtime "/node_modules"))
                     (invoke "cp" "-a" "packages/bb-app/node_modules"
                                  (string-append bb-app "/node_modules")))
                   (for-each (lambda (file)
                               (copy-recursively (string-append "packages/bb-app/" file)
                                                 (string-append bb-app "/" file)))
                             '("package.json" "app" "dist" "server" "host-daemon"))
                   (symlink "../runtime/packages/bb-app"
                            (string-append app "/node_modules/bb-app"))
                   (for-each (lambda (file)
                               (copy-recursively (string-append "apps/desktop/" file)
                                                 (string-append app "/" file)))
                             '("package.json" "assets" "dist"))
                   (invoke "python3" #+native-helper #+es-module-lexer-wasm #+bb-llhttp #+shiki-oniguruma-wasm #+bb-tsx-lexer #+bb-llhttp-6
                           "check" app)
                   (mkdir-p (string-append #$output "/bin"))
                   (let ((launcher (string-append #$output "/bin/bb")))
                     ;; Electron locates resources/app relative to its executable.
                     (for-each (lambda (entry)
                                 (symlink (string-append electron "/" entry)
                                          (string-append lib "/" entry)))
                               ((@ (ice-9 ftw) scandir) electron
                                (lambda (entry)
                                  (not (member entry '("." ".." "electron" "resources" "libffmpeg.so"))))))
                     (let ((ffmpeg (string-append lib "/libffmpeg.so")))
                       (copy-file (string-append electron "/libffmpeg.so") ffmpeg)
                       (chmod ffmpeg #o755)
                       (invoke "patchelf" "--add-rpath"
                               (string-append #$gcc:lib "/lib:" #$glibc "/lib") ffmpeg))
                     (copy-file (string-append electron "/electron")
                                (string-append lib "/bb"))
                     (copy-file #$(file-append bb-electron "/bin/electron") launcher)
                     (chmod launcher #o755)
                     (substitute* launcher
                       (((string-append electron "/electron")) (string-append lib "/bb"))))
                   (mkdir-p (string-append #$output "/share/applications"))
                   (with-output-to-file (string-append #$output "/share/applications/bb.desktop")
                     (lambda ()
                       (format #t "[Desktop Entry]~%Type=Application~%Name=bb~%Exec=~a/bin/bb~%Icon=~a/assets/icon.png~%Categories=Development;IDE;~%" #$output app))))))))
    (native-inputs (modify-inputs (node-inputs 'bb)
                     (prepend roquix:pnpm git-minimal python python-pyyaml patchelf libuv-for-node-lts)))
    (inputs (list bb-electron bash-minimal (list gcc "lib")))
    (home-page "https://getbb.app")
    (synopsis "Desktop workspace for coding agents")
    (description "bb runs coding agents in threads that developers can monitor and steer.")
    (license license:expat)))
