(define-module (roquix packages logseq)
  #:use-module (roquix packages logseq browser)
  #:use-module ((roquix packages node-xyz) #:select (esbuild-0.28.2))
  #:use-module (roquix packages logseq desktop)
  #:use-module (roquix packages logseq distributions)
  #:use-module ((roquix packages npm-origins)
                #:select (npm-vite@8.3.4 npm-rolldown@1.2.13
                          npm-@rolldown/pluginutils@1.0.1))
  #:use-module ((roquix packages node-sources)
                #:select (npm-rolldown+binding-linux-x64-gnu-1.2.13))
  #:use-module (roquix packages logseq cli)
  #:use-module (roquix packages logseq db-classpath)
  #:use-module (roquix packages logseq sqlite)
  #:use-module (roquix packages logseq zvec)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages pkg-config)
  #:use-module ((roquix packages pnpm) #:select (pnpm-10))
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (srfi srfi-1)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages base)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages libevent)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages java)
  #:use-module (gnu packages node)
  #:use-module (gnu packages python)
  #:use-module (gnu packages version-control)
  #:use-module (nongnu packages electron)
  #:use-module (roquix packages logseq classpath)
  #:use-module (roquix packages yarn)
  #:use-module (roquix build-system node))

(define (archive url name hash)
  (origin (method url-fetch) (uri url) (file-name name)
          (sha256 (base32 hash))))

(define cljs-time
  (archive "https://codeload.github.com/logseq/cljs-time/tar.gz/5704fbf48d3478eedcf24d458c8964b3c2fd59a9"
           "cljs-time-5704fbf.tar.gz"
           "0jmspn7b0vprfdzxw082dlbx00akh965r2alq643ff43glbhi4cx"))

(define electron-headers
  (archive "https://electronjs.org/headers/v38.8.6/node-v38.8.6-headers.tar.gz"
           "electron-38.8.6-headers.tar.gz"
           "1z9fvxhm4y15p87q4dldap5sjj1dxjx3sx0znqqxxikdhjd5x2nb"))

(define db-commit "4b57ff485d5beb1157aa8b86e702240057430c5c")

(define db-version "2.0.4")
(define db-source
  (archive (string-append "https://codeload.github.com/logseq/logseq/tar.gz/" db-commit)
           (string-append "logseq-" db-version ".tar.gz")
           "190jml4pfffph31gbnw3fb3r097app88z4bwaswzy5lgjh23vqd1"))

;; OG pins mldoc 1.5.7, for which upstream did not publish a corresponding
;; source revision. Both editions use the parser built alongside the DB
;; CLI. Compare Markdown and Org parsing before changing this dependency.
(define ocaml-js (logseq-ocaml-js db-source db-version))

(define build-pdf-viewer
  (list
   #~(copy-file "node_modules/pdfjs-dist/legacy/web/pdf_viewer.mjs"
                 "resources/js/pdf_viewer3.mjs")
   #~(substitute* "resources/js/pdf_viewer3.mjs"
        (("\\.\\./build/pdf.worker.mjs") "./pdfjs/pdf.worker.mjs")
        (("^//# sourceMappingURL=.*")
         "pdfjsLib.GlobalWorkerOptions.workerSrc = './pdf.worker.mjs';"))))

(define dompurify-2
  (archive "https://codeload.github.com/cure53/DOMPurify/tar.gz/refs/tags/2.3.8"
           "dompurify-2.3.8.tar.gz"
           "0if0yv6si6ydmh1cwdy408gqg8ninmmidpnx79200p1fb8hk83bh"))

(define build-sdk
  #~(begin
      (invoke "node" "node_modules/typescript/bin/tsc" "-p" "libs" "--noCheck")
      ;; Use the SDK's own DOMPurify sources and avoid webpack's browser
      ;; resolution to the prebuilt UMD file in the npm distribution.
      (with-directory-excursion "libs/node_modules/dompurify"
        (invoke #$(file-append esbuild-0.28.2 "/bin/esbuild")
                (if (file-exists? "src/purify.ts") "src/purify.ts" "src/purify.js")
                "--bundle" "--format=esm" "--outfile=../../dist/purify.mjs"
                (if (file-exists? "src/purify.ts")
                    "--define:VERSION=\"3.4.18\"" "--define:VERSION=\"2.3.8\"")))
      (substitute* "libs/dist/LSPlugin.core.js"
        (("from 'dompurify'") "from './purify.mjs'"))
      ;; Use the SDK's webpack settings with the JS emitted by tsc.
      ;; The production analyzer starts an interactive HTTP server.
      (with-directory-excursion "libs"
        (for-each
         (lambda (config)
           (substitute* config
             (("^.*BundleAnalyzerPlugin.*$") "")
             (("[.]/src/LSPlugin[.](core|user)[.]ts" _ kind)
              (string-append "./dist/LSPlugin." kind ".js")))
           (invoke "node" "../node_modules/webpack/bin/webpack.js"
                   "--config" config "--mode" "production"))
         '("webpack.config.core.js" "webpack.config.js"))
        (copy-file "dist/lsplugin.user.js" "../resources/js/lsplugin.user.js"))))

(define og-commit "680b371f0f53968adf678759e9bfd5cb7ea5790c")

(define-public logseq-og
  (package
    (name "logseq-og")
    (version "1.0.0")
    (source
     (archive (string-append "https://codeload.github.com/logseq/og/tar.gz/" og-commit)
              (string-append "logseq-og-" version ".tar.gz")
              "10x1gia4m19yxz35d2f7z149srrf4hab2kg8qi1idmd5b6hljk8y"))
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda* (#:key inputs #:allow-other-keys)
              (define (extract file directory)
                (mkdir-p directory)
                (invoke "tar" "xf" file "-C" directory "--strip-components=1"))
              (define (install-dependencies directory label)
                (with-directory-excursion directory
                  (invoke (string-append (assoc-ref inputs label) "/libexec/install"))))
              (setenv "CC" "gcc")
              (setenv "CXX" "g++")
              (setenv "HOME" (getcwd))
              (extract #$cljs-time ".tools/cljs-time")
              (extract #$electron-headers ".tools/headers")
              (setenv "PATH" (string-append #$yarn-classic "/bin:"
                                            (getenv "PATH")))
              (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
              (setenv "RAYON_NUM_THREADS" "4")
              (setenv "PARCEL_WORKERS" "4")
              (invoke "python3" #$(local-file (canonicalize-path
                                    (search-path %load-path "roquix/packages/logseq/release-lock.py"))) "root")
              (install-dependencies "." "install-logseq-og")
              (with-directory-excursion "tldraw"
                (invoke "python3" #$(local-file (canonicalize-path
                                      (search-path %load-path "roquix/packages/logseq/release-lock.py"))) "tldraw"))
              (install-dependencies "tldraw" "install-logseq-og-tldraw")
              (with-directory-excursion "libs"
                (invoke "python3" #$(local-file (canonicalize-path
                          (search-path %load-path "roquix/packages/logseq/release-lock.py")))
                        "libs"))
              (install-dependencies "libs" "install-logseq-og-libs")
              ;; OG does not include webpack in its renderer. Keep the DB
              ;; toolchain isolated so it cannot change OG's module resolution.
              (extract #$dompurify-2 ".tools/purify")
              (rename-file ".tools/purify/src" "libs/node_modules/dompurify/src")
              (extract #$db-source ".tools/sdk")
              (with-directory-excursion ".tools/sdk"
                (delete-file-recursively "libs")
                (rename-file "../../libs" "libs")
                (install-dependencies "." "sdk-tools")
                #$build-sdk
                (for-each
                 (lambda (file)
                   (copy-file (string-append "resources/js/" file)
                              (string-append "../../resources/js/" file)))
                 '("lsplugin.core.js" "lsplugin.user.js"))
                (rename-file "libs" "../../libs"))
              (delete-file-recursively ".tools/sdk")
              (with-directory-excursion "packages/ui"
                (invoke "python3" #$(local-file (canonicalize-path
                          (search-path %load-path "roquix/packages/logseq/release-lock.py")))
                        "ui"))
              (install-dependencies "packages/ui" "install-logseq-og-ui")
              (delete-file "resources/js/react.development.js")
              (delete-file "resources/js/react-dom.development.min.js")
              (delete-file "node_modules/mldoc/index.js")
              (copy-file (string-append #$ocaml-js "/lib.bc.js") "node_modules/mldoc/index.js")
              #$(build-browser-scripts 'og)
              #$@build-pdf-viewer
              (install-dependencies "packages/amplify" "install-logseq-og-amplify")
              (with-directory-excursion "tldraw/apps/tldraw-logseq"
                (invoke "node" "../../node_modules/.bin/tsup")
                (copy-file "dist/index.js" "../../../src/main/frontend/tldraw-logseq.js"))
              (with-directory-excursion "packages/amplify"
                (setenv "ENABLE_V8_FUNCTIONS" "false")
                (setenv "ENABLE_FAST_API_CALLS" "false")
                (for-each
                 (lambda (module)
                   (with-directory-excursion (string-append "node_modules/" module)
                     (invoke "node"
                             (string-append #$node-lts "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                             "rebuild" (string-append "--nodedir=" #$node-lts))))
                 '("lmdb" "msgpackr-extract" "@parcel/watcher"))
                (invoke "node" "node_modules/.bin/parcel" "build" "./src/amplify.ts"
                        "--no-source-maps"))
              (with-directory-excursion "packages/ui"
                (invoke "node" "../amplify/node_modules/.bin/parcel" "build"
                        "--target" "ui" "--no-source-maps" "--no-autoinstall")
                (copy-file "dist/index.js" "../../resources/js/ui.js"))
              (setenv "NODE_ENV" "production")
              (substitute* "gulpfile.js"
                (("exec\\(`yarn css:build`, \\{\\}\\)")
                 "utils.promisify(cp.execFile)(process.execPath, ['node_modules/.bin/postcss', 'tailwind.all.css', '-o', 'static/css/style.css', '--verbose', '--env', 'production'])"))
              (invoke "node" "node_modules/.bin/gulp" "build")
              (substitute* "shadow-cljs.edn"
                (("https://asset.logseq.com/static/js") "./js"))
              (substitute* "src/dev-cljs/shadow/hooks.clj"
                (("\\(exec \"git\" \"describe\" args\\)") #$(object->string (substring og-commit 0 7))))
              ;; Use local dictionaries instead of downloading them on startup.
              (substitute* "src/electron/electron/window.cljs"
                (("\\(defonce \\*quitting\\?")
                 (string-append
                  "(.on app \"session-created\" (fn [^js s] "
                  "(.setSpellCheckerDictionaryDownloadURL s "
                  "(.-href (.pathToFileURL URL (node-path/join (.getPath app \"userData\") \"dictionaries/\"))))))\n"
                  "(defonce *quitting?")))
              (invoke "java" "-Xmx6g" "-XX:ActiveProcessorCount=4" "-cp"
                      (string-join
                       (append '("src/dev-cljs" "src/test" "src/electron" "src/main"
                                 "src/resources" ".tools/cljs-time/src" "deps/common/src"
                                 "deps/graph-parser/src" "deps/publishing/src" "deps/shui/src"
                                 "deps/db/src")
                               (list #$@logseq-classpath-jars)) ":")
                      "clojure.main" "-m" "shadow.cljs.devtools.cli"
                      "release" "app" "electron" "publishing")
              (with-directory-excursion "static"
                ;; Drop unused telemetry clients before computing the Yarn closure.
                (when (zero? (system* "grep" "-Eq" "@sentry/electron|posthog-js" "electron.js"))
                  (error "review OG desktop telemetry dependencies"))
                (substitute* "package.json"
                  (("^ +\"(@sentry/electron|posthog-js)\":.*,") ""))
                ;; Forge and its makers are for producing upstream installers.
                ;; The three resolution overrides follow static/yarn.lock, which
                ;; differs from the ranges in resources/package.json.
                (invoke "python3"
                        #$(local-file (canonicalize-path
                                       (search-path %load-path "roquix/packages/logseq/release-lock.py"))) "desktop")
                (install-dependencies "." "install-logseq-og-desktop")
                (with-directory-excursion "node_modules/better-sqlite3"
                  (invoke "node"
                          (string-append #$node-lts "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                          "rebuild" (string-append "--nodedir=" (getenv "HOME") "/.tools/headers"))
                  (rename-file "build/Release/better_sqlite3.node" "better_sqlite3.node")
                  (delete-file-recursively "build")
                  (mkdir-p "build/Release")
                  (rename-file "better_sqlite3.node" "build/Release/better_sqlite3.node"))
                (for-each
                 (lambda (name)
                   (let ((dist (string-append "node_modules/" name "/dist")))
                     (delete-file-recursively dist)
                     (copy-recursively (string-append "../.browser/assets/" name "/dist") dist)))
                 '("global-agent" "roarr"))
                #$(install-distributions 'og)
                #$(install-desktop-libraries 'og)
                #$prune-browser-bundles
                (delete-file "node_modules/.yarn-integrity")
                (delete-file "yarn.lock")
                (call-with-output-file "VERSION"
                  (lambda (port) (display #$version port))))))
          (replace 'install
            (lambda _
              (let ((app (string-append #$output "/lib/logseq-og"))
                    (bin (string-append #$output "/bin"))
                    (desktop (string-append #$output "/share/applications")))
                (copy-recursively "static" app)
                (mkdir-p bin)
                (call-with-output-file (string-append bin "/logseq-og")
                  (lambda (port)
                    (format port "#!~a/bin/sh~%export NODE_ENV=production~%export LOCAL_GIT_DIRECTORY=~a~%export LD_LIBRARY_PATH=~a/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}~%exec ~a/bin/electron ~a \"$@\"~%"
                            #$bash-minimal #$git-minimal #$gcc:lib #$electron-38 app)))
                (chmod (string-append bin "/logseq-og") #o755)
                (mkdir-p desktop)
                (call-with-output-file (string-append desktop "/logseq-og.desktop")
                  (lambda (port)
                    (format port "[Desktop Entry]~%Type=Application~%Name=Logseq OG~%Exec=~a/logseq-og %u~%Icon=~a/icons/logseq.png~%Terminal=false~%StartupWMClass=Logseq OG~%MimeType=x-scheme-handler/logseq;~%Categories=Utility;~%"
                            bin app)))))))))
    (native-inputs
     (append
      ;; Before importing each Yarn lock, run release-lock.py in the
      ;; corresponding directory with the same argument as the build.
      ;; packages/amplify uses its original lock.
      (node-inputs 'logseq #:label "sdk-tools" #:lockfile "pnpm-lock.yaml"
                   #:install-flags #~'("--config.node-linker=hoisted")
                   #:manager #~(list #$(file-append pnpm-10 "/bin/pnpm")))
      ;; Source-build exception for OG's block UUID matching and sync:
      ;; bundle diff-merge.umd.cjs from the pinned @logseq/diff-merge@0.2.2
      ;; npm archive.  It contains declarations but no TypeScript sources
      ;; or license notice.  The library's license remains unconfirmed.
      ;; Revisit when upstream publishes the sources and license.  The
      ;; repository linked below (logseq/diff-merge) returned HTTP 404.
      ;; https://github.com/logseq/logseq/pull/9238#issuecomment-1538076607
      (node-inputs 'logseq-og #:label "install-logseq-og"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (node-inputs 'logseq-og-libs #:label "install-logseq-og-libs"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (node-inputs 'logseq-og-ui #:label "install-logseq-og-ui"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (node-inputs 'logseq-og-tldraw #:label "install-logseq-og-tldraw"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (node-inputs 'logseq-og-amplify #:label "install-logseq-og-amplify"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (node-inputs 'logseq-og-desktop #:label "install-logseq-og-desktop"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (list (list "node" node-lts) (list "jdk" openjdk11)
            (list "python" python) (list "libuv" libuv))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/logseq/og")
    (synopsis "File-based knowledge management with Logseq OG")
    (description "Logseq OG is the file-based edition of Logseq.  It stores
linked notes and journals in Markdown or Org files.")
    (license license:agpl3)))

;; Match the Electron version in the DB edition's resources/package.json.
(define logseq-electron
  (package
    (inherit electron-41)
    (version "42.11.16")
    (source
     (origin
       (method url-fetch/zipbomb)
       (uri (string-append "https://github.com/electron/electron/releases/download/v"
                           version "/electron-v" version "-linux-x64.zip"))
       (sha256 (base32 "1q0vxibrcp9axmdgc5yjxl70032k0svm853sh4yciv8jip3rwzp2"))))))

(define (db-script file)
  (local-file (canonicalize-path
               (search-path %load-path (string-append "roquix/packages/logseq/" file)))))

(define-public logseq
  (package
    (name "logseq")
    (version db-version)
    (source db-source)
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (replace 'build
            (lambda* (#:key inputs #:allow-other-keys)
              (setenv "HOME" (getcwd))
              (setenv "CC" "gcc")
              (setenv "CXX" "g++")
              ;; Respect the isolated HOME for runtime locks as well as graphs.
              (substitute* "deps/graph-lifecycle/ownership.cjs"
                (("os\\.userInfo\\(\\)\\.homedir") "os.homedir()"))
              ;; Keep Closure from renaming the Node HTTP server's address
              ;; method when the server is passed through a Clojure map.
              (substitute* "src/main/frontend/worker/db_worker_node.cljs"
                (("\\(\\.address server\\)") "(.address ^js server)"))
              (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
              (setenv "RAYON_NUM_THREADS" "4")
              (setenv "LOGSEQ_BUILD_TIME" "2026-12-04T14:28:04Z")
              (setenv "LOGSEQ_REVISION"
                      #$(string-append version "-0-g" (substring db-commit 0 7)))
              (substitute* "src/dev-cljs/shadow/hooks.clj"
                (("\\(exec \"git\" .*args\\)\\)") "nil"))
              (substitute* "shadow-cljs.edn"
                (("https://asset.logseq.com/static/js") "./js"))
              ;; Guix manages updates.  OG owns the logseq:// handler.
              (substitute* "src/electron/electron/updater.cljs"
                (("\\(\\.checkForUpdates autoUpdater\\)") "(js/Promise.resolve nil)"))
              (substitute* "src/electron/electron/core.cljs"
                (("\\[fileURLToPath\\]") "[fileURLToPath pathToFileURL]")
                (("\\(register-default-protocol-client! app\\)")
                 "(.on app \"session-created\"
                      (fn [^js session]
                        (let [dir (.join node-path (.homedir os) \"dictionaries\")]
                          (.setSpellCheckerDictionaryDownloadURL
                           session (str (.-href (pathToFileURL dir)) \"/\")))))"))
              (invoke (string-append (assoc-ref inputs "renderer") "/libexec/install"))
              ;; The SDK, CLI and desktop each have their own pnpm lockfile.
              (delete-file "pnpm-workspace.yaml")
              (for-each (lambda (dir)
                          (with-directory-excursion dir
                            (invoke (string-append (assoc-ref inputs dir) "/libexec/install"))))
                        '("libs" "cli"))
              (for-each
               (lambda (dir)
                 (let ((file (string-append dir "/node_modules/mldoc/index.js")))
                   (delete-file file)
                   (copy-file (string-append (assoc-ref inputs "cli-js") "/lib.bc.js") file)))
               '("." "cli"))
              #$build-sdk
              ;; Apply Logseq's worker URL changes to the viewer built by Guix.
              #$(build-browser-scripts 'db)
              #$@build-pdf-viewer
              (let ((dist "node_modules/@sqlite.org/sqlite-wasm/dist"))
                (delete-file-recursively dist)
                (mkdir-p dist)
                (install-file (string-append #$logseq-sqlite-wasm "/sqlite3.wasm") dist)
                (copy-file (string-append #$logseq-sqlite-wasm "/sqlite3.mjs")
                           (string-append dist "/index.mjs")))
              (for-each
               (lambda (name)
                 (let ((dir (string-append ".deps/" name)))
                   (mkdir-p dir)
                   (invoke "tar" "xf" (assoc-ref inputs name)
                           "--strip-components=1" "-C" dir)))
               '#$(map car db-git-sources))
              (invoke "python3" #$(db-script "prepare-db.py") #$@db-source-jars)
              (substitute* "gulpfile.js"
                (("pnpm css:build")
                 "node node_modules/postcss-cli/index.js tailwind.all.css -o static/css/style.css --env production"))
              (invoke "node" "node_modules/gulp/bin/gulp.js" "build")
              (invoke "java" "-Xmx7g" "-XX:ActiveProcessorCount=6" "-cp"
                      (string-join (append '#$db-source-paths
                                           (list ".deps/sources.jar" #$@logseq-classpath-jars)) ":")
                      "clojure.main" "-m" "shadow.cljs.devtools.cli" "release"
                      "app" "db-worker" "db-worker-node" "electron" "publishing")
              (invoke "node" "node_modules/webpack/bin/webpack.js" "build"
                      "--mode" "production" "--config-name" "app")
              ;; Use a Vite release compatible with Guix's source-built
              ;; Rolldown binding for both upstream Node bundles.
              (for-each
               (lambda (name archive)
                 (let ((dir (string-append "node_modules/" name)))
                   (delete-file-recursively dir)
                   (mkdir-p dir)
                   (invoke "tar" "xf" archive "--strip-components=1" "-C" dir)))
               '("vite" "rolldown" "@rolldown/pluginutils" "@rolldown/binding-linux-x64-gnu")
               (list #$npm-vite@8.3.4 #$npm-rolldown@1.2.13
                     #$npm-@rolldown/pluginutils@1.0.1
                     #$(car npm-rolldown+binding-linux-x64-gnu-1.2.13)))
              (invoke "node" "scripts/build-db-worker-node-bundle.mjs")
              (copy-recursively (assoc-ref inputs "cli-js") "cli/_build/default")
              (copy-file "cli/vite.config.mjs" "cli/_build/default/vite.config.mjs")
              (with-directory-excursion "cli/_build/default"
                (invoke "node" "../../../node_modules/vite/bin/vite.js" "build"))
              (invoke "node" "scripts/stage-cli-runtime.mjs")
              (invoke "node" "scripts/prepare-desktop-runtime-js.mjs")
              (with-directory-excursion "resources"
                (invoke (string-append (assoc-ref inputs "node-install") "/libexec/install"))
                (delete-file "node_modules/mldoc/index.js")
                (copy-file "../node_modules/mldoc/index.js" "node_modules/mldoc/index.js")
                (delete-file-recursively "node_modules/@zvec/bindings-linux-x64/jieba_dict")
                (copy-recursively #$zvec-node "node_modules/@zvec/bindings-linux-x64")
                ;; Drop CMake's temporary build directories from the loader path.
                (let ((binding "node_modules/@zvec/bindings-linux-x64/zvec_node_binding.node"))
                  (chmod binding #o755)
                  (invoke "patchelf" "--shrink-rpath" binding))
                (with-directory-excursion "node_modules/keytar"
                  (invoke "node"
                          (string-append #$node "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                          "rebuild" (string-append "--nodedir=" #$node))
                  (rename-file "build/Release/keytar.node" "keytar.node")
                  (delete-file-recursively "build")
                  (mkdir-p "build/Release")
                  (rename-file "keytar.node" "build/Release/keytar.node"))
                ;; Node can import js-yaml's CommonJS sources directly. The
                ;; standalone browser bundles of js-yaml and qs are unused.
                (substitute* "node_modules/js-yaml/package.json"
                  (("[.]/dist/js-yaml[.]mjs") "./index.js"))
                (for-each delete-file-recursively
                          '("node_modules/js-yaml/dist" "node_modules/qs/dist"))
                #$(install-distributions 'db)
                #$(install-desktop-libraries 'db)
                #$check-formdata
                #$prune-browser-bundles
                (for-each (lambda (file)
                            (when (file-exists? file) (delete-file file)))
                          '("node_modules/.modules.yaml" "node_modules/.pnpm/lock.yaml")))
              (rename-file "static" "app")
              (for-each delete-file-recursively '("app/mobile" "app/windows"))
              (for-each delete-file (find-files "app" "\\.map$"))
              (delete-file "app/pnpm-lock.yaml")
              ;; Electron and the keyring use productName for the beta profile.
              (with-directory-excursion "app"
                (invoke "node" "-e"
                        "const pkg = require('./package.json');
                         if (pkg.version !== process.argv[1]) throw Error('version mismatch');
                         delete pkg.scripts; delete pkg.devDependencies;
                         Object.assign(pkg, {name: 'logseq', productName: 'Logseq Beta'});
                         require('fs').writeFileSync('package.json', JSON.stringify(pkg));
                         require('fs').writeFileSync('VERSION', pkg.version);" #$version))
              (rename-file "resources/node_modules" "app/node_modules")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
                (with-directory-excursion "cli/_build/default"
                  ;; The agent bridge test writes a temporary shell script.
                  (substitute* "test/node/test/test_cases.js"
                    (("#!/bin/sh") (string-append "#!" (which "sh"))))
                  (setenv "LOGSEQ_CLI_MELANGE_ENTRYPOINT"
                          (string-append (getcwd) "/dist/logseq-cli.js"))
                  (invoke "node" "--test" "test/node/test/test_cases.js"))
                (invoke "node" "--test" "deps/graph-lifecycle/test/graph_names.test.cjs")
                (with-directory-excursion "app"
                  (invoke "node" "-e"
                          "require('keytar'); require('@logseq/graph-lifecycle'); require('mldoc'); require('@zvec/bindings-linux-x64')")))))
          (replace 'install
            (lambda _
              (let ((app (string-append #$output "/lib/logseq"))
                    (bin (string-append #$output "/bin/logseq")))
                (copy-recursively "app" app)
                (install-file "sidecar/embedding_server.py"
                              (string-append #$output "/lib/sidecar"))
                (mkdir-p (string-append #$output "/share/applications"))
                (call-with-output-file
                    (string-append #$output "/share/applications/logseq.desktop")
                  (lambda (port)
                    (format port "[Desktop Entry]~%Type=Application~%Name=Logseq~%Exec=~a~%Icon=~a/icons/logseq.png~%Terminal=false~%Categories=Utility;~%"
                            bin app)))
                (mkdir-p (dirname bin))
                ;; Keep the DB edition's existing home across the package rename.
                (call-with-output-file bin
                  (lambda (port)
                    (format port "#!~a/bin/sh~%set -eu
umask 077
export HOME=\"${XDG_DATA_HOME:-$HOME/.local/share}/logseq-beta\"
export XDG_CONFIG_HOME=\"$HOME/.config\" XDG_CACHE_HOME=\"$HOME/.cache\" XDG_DATA_HOME=\"$HOME/.local/share\" XDG_STATE_HOME=\"$HOME/.local/state\"
mkdir -p \"$HOME\"
export NODE_ENV=production
export XDG_DATA_DIRS=~a/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}
export LD_LIBRARY_PATH=~a/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
exec ~a/bin/electron ~a \"$@\"~%"
                            #$bash-minimal #$gsettings-desktop-schemas
                            #$gcc:lib #$logseq-electron app)))
                (chmod bin #o755)))))))
    (native-inputs
     (append
      db-git-sources
      ;; The groups below correspond to the pnpm locks in the root, libs,
      ;; cli and resources. Import the last three with --omit-dev.
      ;; Check native addon versions in node-sources.scm and the separate
      ;; Zvec and SQLite recipes when updating these locks.
      (append-map
       (lambda (group label)
         (node-inputs group #:label label #:lockfile "pnpm-lock.yaml"
                      #:omit-dev? (not (eq? group 'logseq))
                      #:install-flags #~'("--config.node-linker=hoisted")
                      #:manager #~(list #$(file-append pnpm-10 "/bin/pnpm"))))
       '(logseq logseq-libs logseq-cli logseq-desktop)
       '("renderer" "libs" "cli" "node-install"))
      (list (list "node" node) (list "python" python)
            (list "patchelf" patchelf)
            (list "jdk" openjdk25 "jdk")
            (list "pkg-config" pkg-config) (list "libsecret" libsecret)
            (list "cli-js" ocaml-js))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/logseq/logseq")
    (synopsis "Database edition of Logseq (beta)")
    (description "This beta builds Logseq and its command line tools from
source and uses a separate profile.  It imports file graphs
into a database and does not edit the original Markdown or Org graph in place.")
    (license license:agpl3)))
