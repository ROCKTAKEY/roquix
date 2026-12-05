(define-module (roquix packages pdfjs)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix utils)
  #:use-module (guix build-system gnu)
  #:use-module ((roquix packages rust-crates) #:select ())
  #:use-module (guix build-system cargo)
  #:use-module (roquix build-system node)
  #:use-module (roquix packages wasm)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages node)
  #:use-module ((gnu packages node-xyz) #:select (node-terser))
  #:use-module (gnu packages rust)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages base)
  #:use-module (gnu packages web)
  #:use-module (srfi srfi-1)
  #:use-module ((guix licenses) #:prefix license:))

;; PDF.js consumes generated JS and WASM as a pair.  Keeping each codec in
;; its own derivation lets a codec update reuse the other compiled codecs.
(define %pdfjs-version
  "6.4.299")

(define %pdfjs-commit
  "d0991a0d53f3bb3a7307e3b83f279c1d117aafb3")

(define %pdfjs-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/mozilla/pdf.js/tar.gz/"
                        %pdfjs-commit))
    (file-name (string-append "pdfjs-" %pdfjs-version ".tar.gz"))
    (sha256 (base32 "0rb2ylnjhd4nhwnfn13l4mpl99rl2bw82gcy5s2playapmg09m5c"))))

(define-public qcms-wasm
  (package
    (name "qcms-wasm")
    (version "0.1.0-2ae4ee7")
    (source
     (origin
       (method url-fetch)
       (uri
        "https://codeload.github.com/mozilla/pdf.js.qcms/tar.gz/2ae4ee72334782928210ba4050e3e77d9b2d35be")
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "0z5jwf8rvp6mi7hr40z15vr8sv727mar46g5728h04c43ar3rjn0"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:rust rust-1.95
      #:install-source? #f
      #:cargo-build-flags ''("--release" "--target" "wasm32-unknown-unknown")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'configure 'set-wasm-sysroot
            (lambda _
              (setenv "RUSTFLAGS"
                      (string-append "--sysroot="
                                     #$rust-wasm-sysroot-1.95
                                     " -C linker="
                                     #$(file-append lld-22 "/bin/wasm-ld")))))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (let ((out (assoc-ref outputs "out")))
                (invoke "wasm-bindgen"
                 "--target"
                 "web"
                 "--out-name"
                 "qcms"
                 ;; Match Cargo.toml's wasm-pack metadata: PDF.js supplies
                 ;; the module and rejects generated import.meta.url paths.
                 "--omit-default-module-path"
                 "--out-dir"
                 out
                 "target/wasm32-unknown-unknown/release/qcms_pdf_js.wasm")
                (copy-recursively "js" out))))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (unsetenv "RUSTFLAGS")
                (invoke "cargo" "test" "--offline" "--lib")))))))
    (native-inputs (list wasm-bindgen-cli-0.2.100
                         rust-wasm-sysroot-1.95 lld-22))
    (inputs (cargo-inputs 'qcms-wasm
                          #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/mozilla/pdf.js.qcms")
    (synopsis "PDF.js color management WebAssembly")
    (description "This package builds PDF.js's qcms color management bindings
and their WebAssembly module from source.")
    (license license:expat)))

(define (github-snapshot repository commit hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/" repository "/tar.gz/"
                        commit))
    (file-name (string-append commit ".tar.gz"))
    (sha256 (base32 hash))))

(define %pdfjs-wasm-tests
  (local-file (canonicalize-path (search-path %load-path
                                  "roquix/packages/pdfjs/package-tests/check-pdfjs-wasm.mjs"))))

(define* (pdfjs-codec codec-name
                      bindings
                      core
                      core-variable
                      #:key (prepare #~(lambda _
                                         #t))
                      (build #~(lambda _
                                 (invoke "sh" "compile.sh")))
                      (check #~(lambda _
                                 (invoke "node" #$%pdfjs-wasm-tests "result" #$codec-name)))
                      (license license:asl2.0))
  (package
    (name (string-append "pdfjs-" codec-name "-wasm"))
    (version (string-take (basename (origin-uri bindings)) 10))
    (source
     bindings)
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (replace 'configure
            (lambda* (#:key inputs #:allow-other-keys)
              (setenv "EM_CACHE"
                      (string-append (getcwd) "/em-cache"))
              (setenv #$core-variable
                      (string-append (getcwd) "/core"))
              (setenv "INPUT"
                      (string-append (getcwd) "/src"))
              (setenv "OUTPUT"
                      (string-append (getcwd) "/result/"
                                     #$codec-name))
              (mkdir-p (getenv "OUTPUT"))
              (let ((patches (map canonicalize-path
                                  (find-files "." "\\.patch$"))))
                (mkdir-p "core")
                (invoke "tar"
                        "xf"
                        (assoc-ref inputs "core")
                        "--strip-components=1"
                        "-C"
                        "core")
                (with-directory-excursion "core"
                  (for-each (lambda (patch)
                              (invoke "patch" "-p1" "-i" patch)) patches)))
              (substitute* "compile.sh"
                (("WASM2JS=.*")
                 (string-append "WASM2JS="
                                (which "wasm2js") "\n"))
                (("TERSER=.*")
                 (string-append "TERSER="
                                (which "terser") "\n")))
              (#$prepare)))
          (replace 'build
            #$build)
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (#$check))))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (let ((out (assoc-ref outputs "out")))
                (copy-recursively (getenv "OUTPUT") out)
                (install-file "LICENSE" out)))))))
    (native-inputs (list (list "emscripten" emscripten-4)
                         (list "node" node)
                         (list "binaryen" binaryen)
                         (list "cmake" cmake-minimal)
                         (list "core" core)
                         (list "terser" node-terser)))
    (home-page (string-append "https://github.com/mozilla/pdf.js." codec-name))
    (synopsis (string-append "PDF.js " codec-name
                             " WebAssembly and JavaScript bindings"))
    (description
     "This package compiles a PDF.js codec and its matching
JavaScript bindings, including the JavaScript fallback where supported.")
    (license license)))

(define-public pdfjs-openjpeg-wasm
  (pdfjs-codec "openjpeg"
               (github-snapshot "mozilla/pdf.js.openjpeg"
                "d5f16ba380391d4e32b51834e2e0afa796e402d8"
                "0gf7dgf02z5insdrw0yl91dyx2lr8045mfzpc1gc2zwh62qmfy42")
               (github-snapshot "uclouvain/openjpeg"
                "8314119b067c0fc77834731168daaebd379fdb12"
                "08a3162p5c9gmkz4r5ndfl1rz069pyqjp1086dsfi211pfxfh8z7")
               "OPENJPEG"
               #:license license:bsd-2
               #:build #~(lambda _
                           (for-each (lambda (kind)
                                       (setenv "BUILD_TYPE" kind)
                                       (invoke "sh" "compile_lib.sh"))
                                     '("wasm" "js"))
                           (invoke "sh" "compile.sh"))))

(define-public pdfjs-jbig2-wasm
  (pdfjs-codec "jbig2"
               (github-snapshot "mozilla/pdf.js.jbig2"
                "d11108f08f8a979b3ff9cbc209783ab05927c37b"
                "1g9fxclkd28bjjmhvgfz4dap2ghcxp8xa2shi6v5rgq0nnbvqfhs")
               (github-snapshot "chromium/pdfium"
                "bb1f9f71e7b15afdd5937adf8cfe5807522b882f"
                "0hhk6ybm6i3jqdmxpm69ykw37dnh9ch5yar9v1xpqr339hfqw2aq")
               "PDFIUM"))

(define-public pdfjs-quickjs-wasm
  (pdfjs-codec "quickjs"
               (github-snapshot "mozilla/pdf.js.quickjs"
                "e2c5bfc8194b16f5973eea5e4e025b67be3c1015"
                "0bdpnbzah7giq34j4ff2rh8l8cfgdmdk31b204r3bawlzj3ddapl")
               (github-snapshot "bellard/quickjs"
                "3d5e064e9dd67c70f7962836505a7fa067bf0a4e"
                "0pg02mzb9c6fc481xq155ywx0vi3qygr1rj3mx4lw6p26cax3k5g")
               "QUICKJS"
               #:license license:expat
               #:prepare #~(lambda _
                             (substitute* "compile.sh"
                               (("--closure 1")
                                "--closure 0")))))

(define-public pdfjs-wasm
  (package
    (name "pdfjs-wasm")
    (version %pdfjs-version)
    (source
     %pdfjs-source)
    (build-system node-lock-build-system)
    (arguments
     (list
      #:node node
      #:modules '((roquix build node-lock-build-system)
                  (guix build utils)
                  (ice-9 format))
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (add-after 'install-node-inputs 'prepare-pdfjs
            (lambda* (#:key inputs #:allow-other-keys)
              (for-each delete-file
                        (filter elf-file?
                                (find-files "node_modules" ".*")))
              (setenv "PATH"
                      (string-append (getcwd) "/node_modules/.bin:"
                                     (getenv "PATH")))
              (substitute* "gulpfile.mjs"
                (("let buildNumber = 0;")
                 (string-append "let buildNumber = "
                                #$(last (string-split %pdfjs-version #\.)) ";"))
                (("const buildCommit = .*;")
                 (string-append "const buildCommit = '"
                                #$(string-take %pdfjs-commit 10) "';")))
              (for-each delete-file
                        (find-files "external" "\\.wasm$"))
              (for-each (lambda (name)
                          (copy-recursively (assoc-ref inputs name)
                                            (string-append "external/" name)))
                        '("openjpeg" "jbig2" "quickjs" "qcms"))))
          (replace 'build
            (lambda _
              (invoke "node" "node_modules/gulp/bin/gulp.js" "dist")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node"
                        #$%pdfjs-wasm-tests "external")
                (invoke "node"
                 "--input-type=module"
                 "-e"
                 "import{readFileSync,readdirSync}from'node:fs';import assert from'node:assert/strict';for(const f of readdirSync('build/generic/web/wasm').filter(f=>f.endsWith('.wasm'))){const b=readFileSync('build/generic/web/wasm/'+f);assert(WebAssembly.validate(b),f)}const [version,commit]=process.argv.slice(1);for(const f of ['pdf.mjs','pdf.worker.mjs']){const text=readFileSync('build/generic/build/'+f,'utf8');assert(text.includes('pdfjsVersion = '+version),f);assert(text.includes('pdfjsBuild = '+commit),f)}"
                 #$%pdfjs-version
                 #$(string-take %pdfjs-commit 10)))))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (copy-recursively "build/dist" (assoc-ref outputs "out")))))))
    (native-inputs (cons*
                         (list "qcms" qcms-wasm)
                         (list "openjpeg" pdfjs-openjpeg-wasm)
                         (list "jbig2" pdfjs-jbig2-wasm)
                         (list "quickjs" pdfjs-quickjs-wasm)
                         (node-inputs 'pdfjs)))
    (home-page "https://mozilla.github.io/pdf.js/")
    (synopsis "PDF.js with source-built WebAssembly codecs")
    (description
     "This package builds PDF.js together with its OpenJPEG,
JBIG2, qcms, and QuickJS WebAssembly modules.  The JavaScript worker is built
with the matching generated codec bindings.")
    (license license:asl2.0)))

(define-public t3code-qcms-wasm qcms-wasm)
(define-public t3code-pdfjs-wasm pdfjs-wasm)

;; PDF.js 4.2 calls the synchronous, single-file decoder with two arguments.
(define-public pdfjs-openjpeg-wasm-4.2
  (pdfjs-codec
   "openjpeg"
   (github-snapshot "mozilla/pdf.js.openjpeg"
                    "c8a156844b0c534527ff788c85a646adc4c3a043"
                    "0qvc10r13b4asyqpzaaw5sag299fq6yv6lkm4f37zqaq62fdfd0v")
   (github-snapshot "uclouvain/openjpeg"
                    "39e8c50a2f9bdcf36810ee3d41bcbf1cc78968ae"
                    "0z6p9hs0988y52f4dkx9q44dhrlzyvbs7z19zrklh9r8ziy16bwl")
   "OPENJPEG"
   #:license license:bsd-2
   #:build
   #~(lambda _
       (for-each unsetenv '("CPATH" "C_INCLUDE_PATH" "CPLUS_INCLUDE_PATH" "LIBRARY_PATH"))
       (setenv "PATH" (string-append #$(@ (gnu packages python) python) "/bin:" (getenv "PATH")))
       (invoke "emcmake" "cmake" "-S" "core" "-B" "core/build"
               "-DCMAKE_C_FLAGS=-O3 -msimd128 -msse"
               "-DBUILD_SHARED_LIBS=OFF" "-DOPJ_USE_THREAD=OFF"
               "-DCMAKE_BUILD_TYPE=Release")
       (invoke "cmake" "--build" "core/build" "--target" "openjp2" "-j4")
       (substitute* "compile.sh"
         (("AGGRESSIVE_VARIABLE_ELIMINATION=1") "EXPORTED_RUNTIME_METHODS=HEAPU8"))
       (invoke "sh" "compile.sh"))
   #:check
   #~(lambda _
       (copy-file "result/openjpeg/openjpeg.js" "check-openjpeg.mjs")
       (invoke "node" "--input-type=module" "-e"
               "import init from './check-openjpeg.mjs'; if (typeof init().decode(new Uint8Array(), false) !== 'string') process.exit(1)"))))

(define-public pdfjs-quickjs-wasm-4.2
  (pdfjs-codec
   "quickjs"
   (github-snapshot "mozilla/pdf.js.quickjs"
                    "3ca8f480cd32240378d5e53b759c5e14b76a3549"
                    "0pfp3scgl2ljvnpjz3nvb79nn9fkdqsvvfin6a2rnqjhpskxz19i")
   (github-snapshot "bellard/quickjs"
                    "3f81070e573e3592728dbbbd04c84c498b20d6dc"
                    "0zs0fihkvnzg9k6gqsiial54l01mh20v9bgp9hrbi99iamnlwq6l")
   "QUICKJS"
   #:license license:expat
   #:prepare
   #~(lambda _
       (copy-file "core/LICENSE" "LICENSE")
       (for-each unsetenv '("CPATH" "C_INCLUDE_PATH" "CPLUS_INCLUDE_PATH" "LIBRARY_PATH"))
       (setenv "PATH" (string-append #$(@ (gnu packages python) python) "/bin:" (getenv "PATH")))
       (substitute* "compile.sh"
         (("AGGRESSIVE_VARIABLE_ELIMINATION=1") "ASSERTIONS=0")
         (("USE_ES6_IMPORT_META=0") "USE_ES6_IMPORT_META=1")
         (("--closure 1") "--closure 0")))
   #:check
   #~(lambda _
       (copy-file "result/quickjs/quickjs-eval.js" "check.mjs")
       (invoke "node" "--input-type=module" "-e"
               "import init from './check.mjs'; if(typeof (await init())._init !== 'function') process.exit(1)"))))

(define-public pdfjs-dist-4.2
  (package
    (inherit pdfjs-wasm)
    (name "pdfjs-dist")
    (version "4.2.67")
    (source (github-snapshot "mozilla/pdf.js" "49b388101a53f1ff81390fab8336d02acf06a582"
                             "1pm4n7zngswvpix2phcl5hds692bmf69n2bxp25h106lkx3biiq7"))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'bootstrap)
               (add-before 'install-node-inputs 'normalize-registry
                 (lambda _
                   ;; Only the benchmark comparison tool imports ttest.
                   (invoke "node" "-e"
                           "const fs=require('fs');for(const file of ['package.json','package-lock.json']){const data=require('./'+file);const root=data.packages?.['']||data;delete root.devDependencies.ttest;if(data.packages)for(const name of ['ttest','distributions','cephes'])delete data.packages['node_modules/'+name];fs.writeFileSync(file,JSON.stringify(data))}")
                   (substitute* "package-lock.json"
                     (("http://registry.npmjs.org/") "https://registry.npmjs.org/"))))
               (replace 'build
                 (lambda _
                   (setenv "PATH" (string-append (getcwd) "/node_modules/.bin:" (getenv "PATH")))
                   (copy-file #$(file-append pdfjs-openjpeg-wasm-4.2 "/openjpeg.js")
                              "external/openjpeg/openjpeg.js")
                   (copy-file #$(file-append pdfjs-quickjs-wasm-4.2 "/quickjs-eval.js")
                              "external/quickjs/quickjs-eval.js")
                   (substitute* "gulpfile.mjs"
                     (("let buildNumber = 0;") "let buildNumber = 67;")
                     (("let buildCommit = \"\";") "let buildCommit = '49b388101';")
                     (("safeSpawnSync.*git.*clone.*DIST_REPO_URL.*") ""))
                   (invoke "node" "node_modules/gulp/bin/gulp.js" "dist-pre")))
               (replace 'check
                 (lambda _
                   (invoke "node" "--check" "build/dist/legacy/build/pdf.worker.mjs")))
               (replace 'install (lambda _ (copy-recursively "build/dist" #$output))))))
    (native-inputs (node-inputs 'pdfjs-4-2))))
