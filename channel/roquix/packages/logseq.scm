(define-module (roquix packages logseq)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages pkg-config)
  #:use-module ((roquix packages pnpm) #:select (pnpm-10))
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages base)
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

(define-public logseq-og
  (package
    (name "logseq-og")
    (version "1.0.0")
    (source
     (archive "https://codeload.github.com/logseq/og/tar.gz/680b371f0f53968adf678759e9bfd5cb7ea5790c"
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
              (setenv "NODE_ENV" "production")
              (substitute* "gulpfile.js"
                (("exec\\(`yarn css:build`, \\{\\}\\)")
                 "utils.promisify(cp.execFile)(process.execPath, ['node_modules/.bin/postcss', 'tailwind.all.css', '-o', 'static/css/style.css', '--verbose', '--env', 'production'])"))
              (invoke "node" "node_modules/.bin/gulp" "build")
              (substitute* "shadow-cljs.edn"
                (("https://asset.logseq.com/static/js") "./js"))
              (substitute* "src/dev-cljs/shadow/hooks.clj"
                (("\\(exec \"git\" \"describe\" args\\)") "\"680b371\""))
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
      (node-inputs 'logseq-og #:label "install-logseq-og"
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

;; File graphs can only be imported into the DB edition. Keep the original
;; desktop package and its Yarn inputs available for editing them in place.
(define-public logseq
  (package
    (name "logseq")
    (version "2.0.4")
    (source
     (archive "https://codeload.github.com/logseq/logseq/tar.gz/4b57ff485d5beb1157aa8b86e702240057430c5c"
              (string-append "logseq-" version ".tar.gz")
              "190jml4pfffph31gbnw3fb3r097app88z4bwaswzy5lgjh23vqd1"))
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
              ;; The parent pnpm workspace targets the web renderer.
              (delete-file "pnpm-workspace.yaml")
              (with-directory-excursion "resources"
                (invoke (string-append (assoc-ref inputs "node-install") "/libexec/install"))
                (with-directory-excursion "node_modules/@zvec/bindings-linux-x64"
                  (for-each
                   (lambda (file)
                     (invoke "patchelf" "--set-rpath"
                             (string-append "$ORIGIN:" #$gcc:lib "/lib:"
                                            #$glibc "/lib:" #$libaio "/lib")
                             file))
                   '("zvec_node_binding.node" "libzvec_diskann_plugin.so")))
                (with-directory-excursion "node_modules/keytar"
                  (invoke "node"
                          (string-append #$node "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                          "rebuild" (string-append "--nodedir=" #$node))
                  (rename-file "build/Release/keytar.node" "keytar.node")
                  (delete-file-recursively "build")
                  (mkdir-p "build/Release")
                  (rename-file "keytar.node" "build/Release/keytar.node"))
                (for-each (lambda (file)
                            (when (file-exists? file) (delete-file file)))
                          '("node_modules/.modules.yaml" "node_modules/.pnpm/lock.yaml")))
              (invoke "python3"
                      #$(local-file (canonicalize-path
                                     (search-path %load-path "roquix/packages/logseq/unpack-db.py")))
                      (assoc-ref inputs "desktop") #$version)))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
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
      (node-inputs 'logseq-desktop #:lockfile "pnpm-lock.yaml"
                   #:omit-dev? #t
                   #:install-flags #~'("--config.node-linker=hoisted")
                   #:published-archives
                   '("https://registry.npmjs.org/@zvec/bindings-linux-x64/-/bindings-linux-x64-0.5.0.tgz")
                   #:manager #~(list #$(file-append pnpm-10 "/bin/pnpm")))
      (list (list "node" node) (list "python" python)
            (list "patchelf" patchelf)
            (list "pkg-config" pkg-config) (list "libsecret" libsecret)
            (list "desktop"
                  (archive
                   (string-append "https://github.com/logseq/logseq/releases/download/"
                                  version "/Logseq-linux-x86_64-" version ".zip")
                   (string-append "Logseq-linux-x86_64-" version ".zip")
                   "16pk8p8n6msf3f2xkmrzlqhicml7l7l6n7hg63mi62042m7cq88x")))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/logseq/logseq")
    (synopsis "Database edition of Logseq (beta)")
    (description "This beta uses upstream's compiled Logseq application with
a separate profile and locked desktop dependencies.  It imports file graphs
into a database and does not edit the original Markdown or Org graph in place.")
    (license license:agpl3)))
