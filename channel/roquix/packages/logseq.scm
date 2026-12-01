(define-module (roquix packages logseq)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages base)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages java)
  #:use-module (gnu packages node)
  #:use-module (gnu packages python)
  #:use-module (gnu packages version-control)
  #:use-module (nongnu packages electron)
  #:use-module (roquix packages logseq classpath)
  #:use-module (roquix build-system node))

(define (archive url name hash)
  (origin (method url-fetch) (uri url) (file-name name)
          (sha256 (base32 hash))))

(define yarn-classic
  (archive "https://registry.npmjs.org/yarn/-/yarn-1.22.22.tgz"
           "yarn-1.22.22.tgz"
           "1jji9dwr886bv2ihg21vkjycdjjq039vycay6yzib4cszfbkfzf1"))

(define cljs-time
  (archive "https://codeload.github.com/logseq/cljs-time/tar.gz/5704fbf48d3478eedcf24d458c8964b3c2fd59a9"
           "cljs-time-5704fbf.tar.gz"
           "0jmspn7b0vprfdzxw082dlbx00akh965r2alq643ff43glbhi4cx"))

(define electron-headers
  (archive "https://electronjs.org/headers/v38.8.6/node-v38.8.6-headers.tar.gz"
           "electron-38.8.6-headers.tar.gz"
           "1z9fvxhm4y15p87q4dldap5sjj1dxjx3sx0znqqxxikdhjd5x2nb"))

(define-public pica-image-filters-wasm
  (package
    (name "pica-image-filters-wasm")
    (version "8.0.0")
    (source (archive "https://codeload.github.com/nodeca/pica/tar.gz/a5b3a161e2cceed1f2ba9f973233780a875ec121"
                     "pica-8.0.0.tar.gz"
                     "1m25drg9ljaqcnfqqpbb7b9vh6cwl5q4ah0cld4mx07dpvxqfwhp"))
    (build-system (@ (roquix build-system wasm) wasi-clang-build-system))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (substitute* "lib/mm_unsharp_mask/unsharp_mask.c"
                     (("extern double exp\\(\\);") "extern double exp(double);"))
                   (for-each
                    (lambda (path exports)
                      ;; Pica places the image at linear-memory address zero.
                      (apply invoke "clang" "--target=wasm32" "-ffreestanding"
                             "-fno-delete-null-pointer-checks"
                             "-nostdlib" "-O3" "-Wl,--no-entry,--import-memory,--allow-undefined,-z,stack-size=0"
                             "-o" (string-append (basename path) ".wasm")
                             (string-append path ".c")
                             (map (lambda (name) (string-append "-Wl,--export=" name)) exports)))
                    '("lib/mm_resize/convolve" "lib/mm_unsharp_mask/unsharp_mask")
                    '(("convolve" "convolveHV") ("hsv_v16" "blurMono16" "unsharp")))))
               (replace 'check
                 (lambda _
                   (invoke "node"
                           #$(local-file
                              (canonicalize-path
                               (search-path %load-path
                                 "roquix/packages/logseq/package-tests/check-pica.cjs"))))))
               (replace 'install
                 (lambda _
                   (for-each (lambda (file) (install-file file #$output))
                             '("convolve.wasm" "unsharp_mask.wasm")))))))
    (native-inputs (list node-lts))
    (home-page "https://github.com/nodeca/pica")
    (synopsis "WebAssembly image filters for Pica")
    (description "These filters implement convolution and unsharp masking for Pica.")
    (license license:expat)))

(define-public logseq
  (package
    (name "logseq")
    (version "0.10.15")
    (source
     (archive "https://codeload.github.com/logseq/logseq/tar.gz/03bcefbdf87458f87499abb988ac3b9fac2c07d8"
              (string-append "logseq-" version ".tar.gz")
              "1i7rjp4zf1phi1qcyx29igaxbksmwjrspf97b3d1v6h0nqaalig0"))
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
              (setenv "HOME" (getcwd))
              (extract #$yarn-classic ".tools/yarn")
              (patch-shebang ".tools/yarn/bin/yarn")
              (patch-shebang ".tools/yarn/bin/yarn.js")
              (extract #$cljs-time ".tools/cljs-time")
              (extract #$electron-headers ".tools/headers")
              (setenv "PATH" (string-append (getcwd) "/.tools/yarn/bin:"
                                            (getenv "PATH")))
              (setenv "LD_LIBRARY_PATH" (string-append #$gcc:lib "/lib"))
              (setenv "RAYON_NUM_THREADS" "4")
              (setenv "PARCEL_WORKERS" "4")
              (install-dependencies "." "install-logseq")
              (install-dependencies "tldraw" "install-logseq-tldraw")
              (install-dependencies "packages/amplify" "install-logseq-amplify")
              (with-directory-excursion "tldraw/apps/tldraw-logseq"
                (invoke "node" "../../node_modules/.bin/tsup")
                (copy-file "dist/index.js" "../../../src/main/frontend/tldraw-logseq.js"))
              (with-directory-excursion "packages/amplify"
                (invoke "node" "node_modules/.bin/parcel" "build" "./src/amplify.ts"
                        "--no-source-maps"))
              (setenv "NODE_ENV" "production")
              (substitute* "gulpfile.js"
                (("exec\\(`yarn css:build`, \\{\\}\\)")
                 "utils.promisify(cp.execFile)(process.execPath, ['node_modules/.bin/postcss', 'tailwind.all.css', '-o', 'static/css/style.css', '--verbose', '--env', 'production'])"))
              (invoke "node" "node_modules/.bin/gulp" "build")
              (invoke "python3"
                      #$(local-file (canonicalize-path (search-path %load-path "roquix/build/logseq-wasm.py")))
                      #$pica-image-filters-wasm
                      #$(@ (roquix packages pdfjs) pdfjs-openjpeg-wasm-4.2))
              (substitute* "shadow-cljs.edn"
                (("https://asset.logseq.com/static/js") "./js"))
              (substitute* "src/dev-cljs/shadow/hooks.clj"
                (("\\(exec \"git\" \"describe\" args\\)") "\"03bcefb\""))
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
                (invoke "node" "-e"
                        "const fs=require('fs'),p=require('./package.json'); delete p.devDependencies; Object.assign(p.resolutions, {'string-width':'8.1.0', 'wrap-ansi':'9.0.2', 'strip-ansi':'7.1.2'}); fs.writeFileSync('package.json',JSON.stringify(p))")
                (install-dependencies "." "install-logseq-desktop")
                (invoke "patchelf" "--set-rpath" (string-append #$glibc "/lib")
                        "node_modules/@logseq/rsapi-linux-x64-gnu/rsapi.linux-x64-gnu.node")
                (with-directory-excursion "node_modules/better-sqlite3"
                  (setenv "CC" "gcc")
                  (setenv "CXX" "g++")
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
              (let ((app (string-append #$output "/lib/logseq"))
                    (bin (string-append #$output "/bin"))
                    (desktop (string-append #$output "/share/applications")))
                (copy-recursively "static" app)
                (mkdir-p bin)
                (call-with-output-file (string-append bin "/logseq")
                  (lambda (port)
                    (format port "#!~a/bin/sh~%export NODE_ENV=production~%export LOCAL_GIT_DIRECTORY=~a~%export LD_LIBRARY_PATH=~a/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}~%exec ~a/bin/electron ~a \"$@\"~%"
                            #$bash-minimal #$git-minimal #$gcc:lib #$electron-38 app)))
                (chmod (string-append bin "/logseq") #o755)
                (mkdir-p desktop)
                (call-with-output-file (string-append desktop "/logseq.desktop")
                  (lambda (port)
                    (format port "[Desktop Entry]~%Type=Application~%Name=Logseq~%Exec=~a/logseq %u~%Icon=~a/icons/logseq.png~%Terminal=false~%StartupWMClass=Logseq~%MimeType=x-scheme-handler/logseq;~%Categories=Utility;~%"
                            bin app)))))))))
    ;; Parcel, tsup, and the desktop file-sync API load these pinned native
    ;; modules. Prefer a shared source recipe whenever
    ;; the catalog provides one for the locked version.
    (native-inputs
     (append
      (node-inputs 'logseq #:label "install-logseq"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines"))
      (node-inputs 'logseq-tldraw #:label "install-logseq-tldraw"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines")
                  #:published-archives
                  '("https://registry.npmjs.org/@swc/core-linux-x64-gnu/-/core-linux-x64-gnu-1.3.102.tgz"
                    "https://registry.npmjs.org/esbuild-linux-64/-/esbuild-linux-64-0.15.14.tgz"))
      (node-inputs 'logseq-amplify #:label "install-logseq-amplify"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines")
                  #:published-archives
                  '("https://registry.npmjs.org/@lmdb/lmdb-linux-x64/-/lmdb-linux-x64-2.5.2.tgz"
                    "https://registry.npmjs.org/@msgpackr-extract/msgpackr-extract-linux-x64/-/msgpackr-extract-linux-x64-3.0.2.tgz"
                    "https://registry.npmjs.org/@parcel/fs-search/-/fs-search-2.8.3.tgz"
                    "https://registry.npmjs.org/@parcel/hash/-/hash-2.8.3.tgz"
                    "https://registry.npmjs.org/@parcel/optimizer-image/-/optimizer-image-2.8.3.tgz"
                    "https://registry.npmjs.org/@parcel/transformer-js/-/transformer-js-2.8.3.tgz"
                    "https://registry.npmjs.org/@parcel/watcher/-/watcher-2.1.0.tgz"
                    "https://registry.npmjs.org/lightningcss-linux-x64-gnu/-/lightningcss-linux-x64-gnu-1.19.0.tgz"))
      (node-inputs 'logseq-desktop #:label "install-logseq-desktop"
                  #:lockfile "yarn.lock" #:install-flags #~'("--ignore-engines")
                  #:published-archives
                  '("https://registry.npmjs.org/@logseq/rsapi-linux-x64-gnu/-/rsapi-linux-x64-gnu-0.0.92.tgz"))
      (list (list "node" node-lts) (list "jdk" openjdk11)
            (list "patchelf" patchelf) (list "python" python))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://github.com/logseq/logseq")
    (synopsis "Privacy-first knowledge management and collaboration platform")
    (description "Logseq is a privacy-first platform for knowledge management and collaboration.")
    (license license:agpl3)))
