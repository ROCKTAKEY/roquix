(define-module (roquix packages node-wasm)
  #:use-module (roquix packages typescript)
  #:use-module (guix packages)
  #:use-module (guix modules)
  #:use-module (guix gexp)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix utils)
  #:use-module (guix build-system gnu)
  #:use-module ((roquix packages rust-crates)
                #:select ())
  #:use-module (guix build-system cargo)
  #:use-module (roquix build-system cargo-wasm-bindgen)
  #:use-module (roquix build-system wasm)
  #:use-module (roquix build-system node)
  #:use-module (roquix packages wasm)
  #:use-module (roquix packages wasm-module)
  #:use-module (roquix packages node-xyz)
  #:use-module (gnu packages guile)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages python)
  #:use-module (gnu packages node)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages base)
  #:use-module (gnu packages web)
  #:use-module (srfi srfi-1)
  #:use-module ((guix licenses)
                #:prefix license:))

(define-public quickjs-emscripten-wasm
  (hidden-package
   (package
     (name "quickjs-emscripten-wasm")
     (version "0.23.0")
     (source
      (origin
        (method url-fetch)
        (uri (string-append "https://codeload.github.com/justjake/"
                            "quickjs-emscripten/tar.gz/refs/tags/v" version))
        (file-name (string-append name "-" version ".tar.gz"))
        (sha256
         (base32 "1jbh89w9dsc9asbd1sakhnqlfxb6lfg2agjiv209zp8rzn212xfj"))))
     (build-system gnu-build-system)
     (arguments
      (list
       #:phases
       #~(modify-phases %standard-phases
           (replace 'configure
             (lambda _
               (setenv "HOME" (getcwd))
               (setenv "EM_CACHE" (string-append (getcwd) "/emscripten-cache"))
               (setenv "EMCC_CORES" (number->string (parallel-job-count)))
               ;; The generator only uses APIs provided by Node's fs module.
               (substitute* "generate.ts"
                 (("\"fs-extra\"") "\"node:fs\"")
                 (("require.main === module") "true"))
               (rename-file "generate.ts" "generate.mts")
               (invoke "node" "generate.mts" "symbols" "symbols.json")))
           (replace 'build
             (lambda _
               ;; Match the synchronous release ABI used by pac-resolver.
               ;; SINGLE_FILE generates a fresh WASM payload and its JS loader.
               (apply invoke "emcc" "c/interface.c"
                      "-o" "quickjs.cjs" "-Oz" "-flto" "--no-entry"
                      "-D_GNU_SOURCE" "-DCONFIG_VERSION=\"2021-03-27\""
                      "-DCONFIG_STACK_CHECK" "-DCONFIG_BIGNUM"
                      "-sMODULARIZE=1" "-sEXPORT_NAME=QuickJSRaw"
                      "-sSINGLE_FILE=1" "-sFILESYSTEM=0"
                      "-sALLOW_MEMORY_GROWTH=1" "-sALLOW_TABLE_GROWTH=1"
                      "-sSTACK_SIZE=5242880"
                      "-sEXPORTED_FUNCTIONS=@symbols.json"
                      (string-append
                       "-sEXPORTED_RUNTIME_METHODS=['cwrap','stringToUTF8',"
                       "'lengthBytesUTF8','UTF8ToString','HEAPU8']")
                      (map (lambda (file) (string-append "quickjs/" file))
                           '("quickjs.c" "libregexp.c" "libunicode.c"
                             "cutils.c" "quickjs-libc.c" "libbf.c")))))
           (replace 'check
             (lambda* (#:key tests? #:allow-other-keys)
               (when tests?
                 (invoke "node"
                         #$(local-file
                            (canonicalize-path
                             (search-path %load-path
                              "roquix/packages/marp/check-quickjs-wasm.cjs")))
                         (string-append (getcwd) "/quickjs.cjs")))))
           (add-after 'build 'build-javascript
             (lambda _
               (let ((directory (string-append #$output "/npm")))
                 ;; The scoped distribution exposes only the synchronous release VM.
                 (substitute* "ts/variants.ts"
                   (("const mod = await import.*WASM_(DEBUG|RELEASE_ASYNC).*")
                    "throw new Error('not implemented');\n"))
                 (substitute* "package.json"
                   (("\"name\": \"quickjs-emscripten\"")
                    "\"name\": \"@tootallnate/quickjs-emscripten\""))
                 (invoke #$(file-append typescript-5 "/bin/tsc") "--noCheck" "--declaration" "--sourceMap"
                         "--target" "es2020" "--module" "commonjs"
                         "--esModuleInterop" "--rootDir" "ts" "--outDir"
                         (string-append directory "/dist") "ts/index.ts")
                 (install-file "ts/generated/emscripten-module.WASM_RELEASE_SYNC.d.ts"
                               (string-append directory "/dist/generated"))
                 (install-file "c/interface.c" (string-append directory "/c"))
                 (for-each (lambda (path) (install-file path directory))
                           '("package.json" "README.md" "LICENSE")))))
           (replace 'install
             (lambda _
               (install-file "quickjs.cjs" #$output)
               (copy-file "quickjs.cjs"
                          (string-append #$output "/npm/dist/generated/"
                                         "emscripten-module.WASM_RELEASE_SYNC.js")))))))
     (native-inputs (list emscripten-4 node))
     (home-page "https://github.com/justjake/quickjs-emscripten")
     (synopsis "QuickJS WebAssembly for Marp's proxy resolver")
     (description
      "This package compiles QuickJS and its synchronous Emscripten interface
from C sources for use by Marp's proxy auto-configuration resolver.")
     (license license:expat))))

(define %prepare-wasm-cache
  #~(lambda _
      (setenv "HOME"
              (getcwd))
      (setenv "EM_CACHE"
              (string-append (getcwd) "/emscripten-cache"))
      (setenv "EMCC_CORES"
              (number->string (parallel-job-count)))))

(define-public vscode-oniguruma
  (let ((commit "08d36110c5670c815ad6d6f969e578049d209080"))
    (package
      (name "vscode-oniguruma")
      (version "2.0.1")
      (source (origin
                (method url-fetch)
                (uri (string-append "https://codeload.github.com/microsoft/vscode-oniguruma/tar.gz/refs/tags/v" version))
                (file-name (string-append name "-" version ".tar.gz"))
                (sha256 (base32 "0q3av7bn5cqwjdrgw190skppmck1cr64d4q9lv7bc1zv072msard"))))
      (build-system node-emscripten-build-system)
      (native-inputs
       (list (list "cmake" cmake-minimal) (list "python" python)
             (list "esbuild" esbuild-0.28.2)
             (list "oniguruma-source"
                   (origin
                     (method url-fetch)
                     (uri (string-append "https://codeload.github.com/kkos/oniguruma/tar.gz/" commit))
                     (file-name (string-append "oniguruma-" commit ".tar.gz"))
                     (sha256 (base32 "0vqfz84zkdap47v70n0plhr1ajrwwmzq4lp6jp54a4p7nq0xqyqr"))))))
      (arguments
       (list #:phases
             #~(modify-phases %standard-phases
                 (add-before 'build 'configure-oniguruma
                   (lambda* (#:key inputs #:allow-other-keys)
                     (invoke "tar" "xf" (assoc-ref inputs "oniguruma-source")
                             "-C" "deps/oniguruma" "--strip-components=1")
                     (for-each unsetenv (list "C_INCLUDE_PATH" "CPLUS_INCLUDE_PATH" "CPATH" "LIBRARY_PATH"))
                     (invoke "emcmake" "cmake" "-S" "deps/oniguruma" "-B" "onig-build"
                             "-DBUILD_SHARED_LIBS=OFF" "-DBUILD_TESTING=OFF")))
                 (replace 'build
                   (lambda _
                     (invoke "cmake" "--build" "onig-build" "--target" "onig"
                             "-j" (number->string (parallel-job-count)))
                     (mkdir-p "release")
                     (invoke "em++" "-O2" (car (find-files "onig-build" "^libonig\\.a$"))
                             "src/onig.cc" "-Ideps/oniguruma/src" "-Ionig-build"
                             "--bind" "-sENVIRONMENT=shell" "-sFILESYSTEM=0"
                             "-sMODULARIZE=1" "-sEXPORT_NAME=Onig" "-sALLOW_MEMORY_GROWTH=1"
                             "-sEXPORTED_RUNTIME_METHODS=['UTF8ToString']" "-o" "src/onig.js")
                     (invoke "esbuild" "src/index.ts" "--bundle" "--platform=neutral" "--format=cjs"
                             "--outfile=release/main.js")
                     (copy-file "src/onig.wasm" "release/onig.wasm")))
                 (replace 'check (lambda _ (invoke "node" "-e" "require('./release/main.js')")))
                 (replace 'install
                   (lambda _
                     (mkdir-p #$output)
                     (copy-recursively "release" (string-append #$output "/release"))
                     (for-each (lambda (file) (install-file file #$output))
                               '("package.json" "main.d.ts" "LICENSE.txt" "NOTICES.txt")))))))
      (home-page "https://github.com/microsoft/vscode-oniguruma")
      (synopsis "WebAssembly bindings for Oniguruma")
      (description "This package builds the Oniguruma regular expression engine for VS Code.")
      (license license:expat))))

(define-public shiki-oniguruma-wasm
  (package
    (inherit vscode-oniguruma)
    (name "shiki-oniguruma-wasm")
    (version "1.7.0")
    (source
     (origin
       (inherit (package-source vscode-oniguruma))
       (uri (string-append "https://codeload.github.com/microsoft/vscode-oniguruma/tar.gz/v"
                           version))
       (file-name (string-append "vscode-oniguruma-" version ".tar.gz"))
       (sha256 (base32 "1451rsqrk3cqqa2r229aq9wjgkhbhw4lrh1m8h102cqdcyfjliqf"))))
    ;; Shiki calls the named C exports directly and supplies its own JS loader.
    (arguments
     (substitute-keyword-arguments (package-arguments vscode-oniguruma)
       ((#:phases phases)
        #~(modify-phases #$phases
            (replace 'build
              (lambda _
                (invoke "cmake" "--build" "onig-build" "--target" "onig"
                        "-j" (number->string (parallel-job-count)))
                (invoke "em++" "-O2" "--minify" "0" "--no-entry"
                        "src/onig.cc" "-Ideps/oniguruma/src" "-Ionig-build"
                        (car (find-files "onig-build" "^libonig\\.a$"))
                        "-sFILESYSTEM=0" "-sALLOW_MEMORY_GROWTH=1"
                        "-o" "onig.js")))
            (replace 'check
              (lambda _
                (invoke "node" "-e"
                        "const m=new WebAssembly.Module(require('node:fs').readFileSync('onig.wasm')); if (!WebAssembly.Module.exports(m).some(x=>x.name==='createOnigScanner')) process.exit(1)")))
            (replace 'install (lambda _ (install-file "onig.wasm" #$output)))))))))

(define-public yoga-wasm
  (hidden-package
    (package
      (name "yoga-wasm")
      (version "3.2.1")
      (source
        (origin
          (method url-fetch)
          (uri "https://codeload.github.com/facebook/yoga/tar.gz/v3.2.1")
          (file-name "yoga-3.2.1.tar.gz")
          (sha256 (base32 "0mcb11d9ph36m6lb40akqiphnsdv66p3yg42za7hv0px66n9kcw6"))))
      (build-system gnu-build-system)
      (arguments
        (list
          #:phases
          #~(modify-phases %standard-phases
              (add-after 'unpack 'prepare-emscripten #$%prepare-wasm-cache)
              (replace 'configure
                (lambda _
                  ;; Closure only minifies the JS loader; esbuild handles that
                  ;; in the consuming TUI build, without a downloaded Java tool.
                  (substitute* "javascript/CMakeLists.txt"
                    (("--closure 1") "--closure 0")
                    ((".*--memory-init-file.*") ""))
                  (invoke "emcmake" "cmake" "-S" "javascript" "-B" "wasm-build")))
              ;; CMake calls Emscripten's internal compiler path directly.
              ;; emmake keeps host include paths out of those child processes.
              (replace 'build
                (lambda _ (invoke "emmake" "cmake" "--build" "wasm-build" "-j"
                                  (number->string (parallel-job-count)))))
              (replace 'check
                (lambda* (#:key tests? #:allow-other-keys)
                  (when tests?
                    (copy-file "javascript/binaries/yoga-wasm-base64-esm.js" "yoga.mjs")
                    (invoke "node" "--input-type=module" "-e"
                      "import load from './yoga.mjs'; const yoga = await load(); if (!yoga) throw Error('Yoga failed to initialize');"))))
              (add-after 'build 'build-javascript
                (lambda _
                  (let ((directory (string-append #$output "/npm")))
                    (with-directory-excursion "javascript"
                      (apply invoke #$(file-append typescript-5 "/bin/tsc")
                             "--target" "es2022" "--module" "esnext" "--noCheck"
                             "--rewriteRelativeImportExtensions" "--declaration" "--sourceMap"
                             "--rootDir" "src" "--outDir" (string-append directory "/dist/src")
                             (find-files "src" "\\.ts$"))
                      (substitute* "package.json"
                        (("\\./src/index.ts" _)
                         "./dist/src/index.js")
                        (("\"types\": \"./dist/src/index.js\"")
                         "\"types\": \"./dist/src/index.d.ts\"")
                        (("\\./src/load.ts") "./dist/src/load.js"))
                      (install-file "package.json" directory)
                      (install-file "README.md" directory)
                      (install-file "../LICENSE" directory)
                      (copy-recursively "src" (string-append directory "/src"))))))
              (replace 'install
                (lambda _
                  (install-file "javascript/binaries/yoga-wasm-base64-esm.js"
                                (string-append #$output "/npm/dist/binaries"))
                  (copy-file "javascript/binaries/yoga-wasm-base64-esm.js"
                             (string-append #$output "/yoga-wasm-base64-esm.js")))))))
      (native-inputs (list emscripten-4 python cmake-minimal node))
      (home-page "https://www.yogalayout.dev/")
      (synopsis "Source-built Yoga WebAssembly for Hermes Ink")
      (description "This package builds Yoga's JavaScript binding and embedded WebAssembly from C++ sources using the shared Guix Emscripten toolchain.")
      (license license:expat))))

(define-public es-module-lexer-wasm
  (hidden-package
    (package
      (name "es-module-lexer-wasm")
      (version "2.3.2")
      (source
        (origin
          (method url-fetch)
          (uri "https://codeload.github.com/guybedford/es-module-lexer/tar.gz/2.3.2")
          (file-name "es-module-lexer-2.3.2.tar.gz")
          (sha256 (base32 "0lr85ljdmk5nq7kmz7d6vflkagbzxx4cqj7vsmmis4gpwdcs4sc3"))))
      (build-system node-emscripten-build-system)
      (arguments
        (list
          #:phases
          #~(modify-phases %standard-phases
              (replace 'build
                (lambda _
                  (mkdir-p "lib")
                  (for-each
                    (lambda (minimal?)
                      (apply invoke "emcc" "src/lexer.c" "-o"
                        (if minimal? "lib/lexer.min.wasm" "lib/lexer.wasm")
                        "-Oz" "-flto" "--no-entry" "-sSTANDALONE_WASM=1"
                        (string-append "-sEXPORTED_FUNCTIONS="
                          (if minimal?
                            "['_parse','_sa','_e','_ri','_re','_it','_is','_ie','_ss','_ip','_se','_ai','_id','_es','_ee','_els','_ele','___heap_base']"
                            "['_parse','_sa','_e','_ri','_re','_it','_is','_ie','_ss','_ip','_se','_ai','_id','_es','_ee','_els','_ele','_ess','_f','_ms','_ra','_rsa','_aks','_ake','_avs','_ave','___heap_base']"))
                        "-sSUPPORT_LONGJMP=0" "-sALLOW_MEMORY_GROWTH=1"
                        "-sERROR_ON_UNDEFINED_SYMBOLS=0"
                        "-Wno-logical-op-parentheses" "-Wno-parentheses"
                        (if minimal? '("-DLEXER_MIN") '())))
                    '(#f #t))))
              (replace 'check
                (lambda* (#:key tests? #:allow-other-keys)
                  (when tests?
                    (invoke "node" "--input-type=module" "-e"
                      "import fs from 'node:fs'; for (const p of ['lib/lexer.wasm','lib/lexer.min.wasm']) { const m = new WebAssembly.Module(fs.readFileSync(p)); if (!WebAssembly.Module.exports(m).some(e=>e.name==='parse')) throw Error(p); }"))))
              (replace 'install
                (lambda _
                  (mkdir-p #$output)
                  (copy-file "lib/lexer.wasm" (string-append #$output "/lexer.wasm"))
                  (copy-file "lib/lexer.min.wasm" (string-append #$output "/lexer.min.wasm")))))))
      (home-page "https://github.com/guybedford/es-module-lexer")
      (synopsis "Source-built ECMAScript module lexer WebAssembly")
      (description "This package compiles the full and minimal ECMAScript module lexers from C source for use by their JavaScript loaders.")
      (license license:expat))))

(define-public one-ini-wasm
  (package
    (name "one-ini-wasm")
    (version "0.1.1")
    (source
     (origin
       (method url-fetch)
       (uri "https://codeload.github.com/one-ini/core/tar.gz/365f246526226e905d746e707a80941b0be24e3e")
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "17lk7pq4dkizbfn59x45fm31gywfni7gwi211lmsyx7fj01n0rhf"))))
    (build-system cargo-wasm-bindgen-build-system)
    (arguments
     (list #:wasm-target "nodejs"
           #:cargo-test-flags ''("--lib" "--tests")
           #:wasm-modules (list (wasm-module #:crate "one-ini" #:stem "one_ini"
                                             #:destination "pkg"))
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'check 'use-host-toolchain-for-tests
                 (lambda _ (unsetenv "RUSTFLAGS")))
               (add-after 'install 'finish-node-package
                 (lambda _
                   (let ((pkg (string-append #$output "/pkg")))
                     (install-file "LICENSE" pkg)
                     (install-file "README.md" pkg)
                     (with-output-to-file (string-append pkg "/package.json")
                       (lambda ()
                         (display "{\"name\":\"@one-ini/wasm\",\"version\":\"")
                         (display #$version)
                         (display "\",\"license\":\"MIT\",\"main\":\"one_ini.js\",\"types\":\"one_ini.d.ts\"}"))))
                   (invoke "node" "-e"
                           "const a = require('node:assert/strict'), p = require(process.argv[1]);
a.equal(p.version(), '0.1.1');
a.deepEqual([...p.parse_to_uint32array(Buffer.from('root=true\\n'))],
            [p.TokenTypes.Key, 0, 4, p.TokenTypes.Value, 5, 9]);
a.deepEqual(p.parse_to_json('root=true\\n').body, [{ type: 'Pair', key: 'root', value: 'true' }]);"
                           (string-append #$output "/pkg")))))))
    (native-inputs (list wasm-bindgen-cli-0.2.129 node))
    (inputs (cargo-inputs 'one-ini-wasm #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/one-ini/core")
    (synopsis "EditorConfig INI parser for Node.js")
    (description "One INI parses EditorConfig files into tokens and syntax trees.")
    (license license:expat)))

(define %betteroffice-opc
  (wasm-module #:crate "betteroffice-opc"
               #:stem "ooxml_opc"
               #:destination "docx/src/wasm/generated/opc"
               #:features '("wasm")))

(define %betteroffice-docx-edit
  (wasm-module #:crate "betteroffice-docx-edit"
               #:stem "docx_edit"
               #:destination "docx/src/wasm/generated/edit"
               #:features '("wasm" "tiff" "metafile" "heap-stats")))

(define %betteroffice-docx-modules
  (list %betteroffice-opc
        (wasm-module #:crate "betteroffice-docx-layout"
                     #:stem "docx_layout"
                     #:destination "docx/src/wasm/generated/layout")
        %betteroffice-docx-edit
        (wasm-module #:crate "betteroffice-docx-parse"
                     #:stem "docx_parse"
                     #:destination "docx/src/wasm/generated/parse"
                     #:features '("wasm" "tiff" "metafile"))))

(define %betteroffice-pptx-xlsx-modules
  (list (wasm-module #:crate "pptx-wasm"
                     #:stem "pptx_wasm"
                     #:destination
                     "pptx/src/wasm/generated")
        (wasm-module #:crate "xlsx-wasm"
                     #:stem "xlsx_wasm"
                     #:destination
                     "xlsx/src/wasm/generated")))

(define* (make-betteroffice-wasm package-name release revision digest
                                components modules bindgen #:key yrs-source)
    (package
      (name package-name)
      (version release)
      (source
       (origin
         (method url-fetch)
         (uri (string-append
               "https://codeload.github.com/openooxml/betteroffice/tar.gz/"
               revision))
         (file-name (string-append name "-" version ".tar.gz"))
         (sha256
          (base32 digest))))
      (build-system cargo-wasm-bindgen-build-system)
      (arguments
       (list
        #:wasm-modules modules
        #:wasm-target "web"
        #:phases
        (with-extensions (list guile-json-4)
          (with-imported-modules
              (source-module-closure '((roquix build t3code staging))
                                     #:select? (lambda (module)
                                                 (memq (car module) '(guix roquix))))
            #~(modify-phases %standard-phases
                #$@(if yrs-source
                       (list
                        #~(add-after 'unpack 'use-local-yrs
                            (lambda _
                              (substitute* '("Cargo.toml" "bindings/Cargo.toml"
                                             "apps/native-viewer/Cargo.toml" "fuzz/Cargo.toml")
                                (("yrs = \\{ git = \"https://github.com/openooxml/y-crdt.git\", rev = \"[0-9a-f]+\" \\}")
                                 (string-append "yrs = { path = \"" #$yrs-source "/yrs\" }"))))))
                       '())
                (add-after 'unpack 'adapt-to-wasm-sysroot
                  (lambda _
                    ;; Rust 1.95 lacks isolate_lowest_one; x & -x selects the same bit.
                    (substitute* (filter file-exists? '("crates/docx-edit/src/resident_geometry.rs"
                                                        "crates/xlsx-render/src/geometry.rs"))
                      (("([a-z]+)\\.isolate_lowest_one\\(\\)" _ value)
                       (string-append "(" value " & " value ".wrapping_neg())")))))
                (add-before 'build 'disable-lto
                  (lambda _
                    ;; Whole-program LTO exhausts memory when linking the DOCX editor.
                    (setenv "CARGO_PROFILE_RELEASE_LTO" "false")))
                (add-before 'install 'copy-typescript-sources
                  (lambda* (#:key outputs #:allow-other-keys)
                    (let ((out (assoc-ref outputs "out")))
                      (for-each (lambda (package)
                                  (copy-recursively
                                   (string-append "packages/" package)
                                   (string-append out "/" package))
                                  (copy-recursively
                                   "shared" (string-append out "/" package "/shared")))
                                '#$components))))
                (add-after 'install 'stage-npm-directories
                  (lambda _
                    (for-each
                     (lambda (component)
                       ((@ (roquix build t3code staging) stage-office-sources)
                        (string-append #$output "/npm/" component)
                        (string-append #$output "/" component)))
                     '#$components)))
                (delete 'check)
                (add-after 'install 'check-bindings
                  (lambda* (#:key outputs tests? #:allow-other-keys)
                    (when tests?
                      #$@(map (lambda (module)
                                #~(let ((prefix
                                         (string-append
                                          (assoc-ref outputs "out") "/"
                                          #$(wasm-module-destination module) "/"
                                          #$(wasm-module-stem module))))
                                    (invoke "node" "--input-type=module" "-e"
                                            (string-append
                                             "import {readFileSync} from 'node:fs'; import {initSync} from '"
                                             prefix
                                             ".js'; initSync({module:readFileSync('"
                                             prefix "_bg.wasm')});")))) modules)))))))))
      (native-inputs (list bindgen rust-wasm-sysroot-1.95
                           lld-22 node))
      (inputs (cargo-inputs (string->symbol name)
                            #:module '(roquix packages rust-crates)))
      (home-page "https://github.com/openooxml/betteroffice")
      (synopsis "Source-built document WebAssembly and JavaScript bindings")
      (description
       "This package builds BetterOffice's WebAssembly cores and
  matching JavaScript bindings, together with the TypeScript sources consumed
  by T3 Code's web build.")
      (license license:asl2.0)))

(define %betteroffice-0.6-modules
  (append
   (list %betteroffice-opc
         %betteroffice-docx-edit
         (wasm-module #:crate "betteroffice-docx-parse" #:stem "docx_parse"
                      #:destination "docx/src/wasm/generated/parse"
                      #:features '("wasm-layout" "tiff" "metafile"))
         (wasm-module #:crate "betteroffice-docx-layout" #:artifact "docx_layout"
                      #:stem "docx_query" #:destination "docx/src/wasm/generated/query"
                      #:features '("wasm-query"))
         (wasm-module #:crate "metafile-svg-wasm" #:stem "metafile_svg_wasm"
                      #:destination "pptx/src/wasm/generated"))
   (map (lambda (component)
          (wasm-module #:crate "betteroffice-ooxml-font-preflight"
                       #:artifact "ooxml_font_preflight"
                       #:stem (string-append component "_preflight")
                       #:destination (string-append component "/src/wasm/generated/preflight")
                       #:default-features? #f #:features (list "wasm" component)))
        '("docx" "pptx" "xlsx"))
   %betteroffice-pptx-xlsx-modules
   (map (lambda (component)
          (wasm-module #:crate (string-append component "-wasm")
                       #:artifact (string-append component "_wasm")
                       #:stem (string-append component "_wasm_lean")
                       #:destination (string-append component "/src/wasm/generated")
                       #:default-features? #f))
        '("pptx" "xlsx"))))

(define-public betteroffice-wasm
  (make-betteroffice-wasm "betteroffice-wasm" "0.6.1"
                          "9655353dcf94b46db8abf4072d326a2b236fbbf8"
                          "1cijx0hc9sq08qdqj05cj612p41byv4mdapq164ikbah0hliwlx8"
                          '("docx" "pptx" "xlsx")
                          %betteroffice-0.6-modules
                          wasm-bindgen-cli-0.2.129
                          #:yrs-source (@@ (roquix packages rust-crates)
                                          rust-yrs-0.27.3.5349f4e)))

(define-public opencode-docx
  (make-betteroffice-wasm "opencode-docx" "0.4.3"
                          "da04b4356d75ab78379312e7523c5442b1660692"
                          "1xpfblvp6ngdvsnkkbrnawry4qlrv1q1vrfz3bann1b1mvikxx9m"
                          '("docx") %betteroffice-docx-modules wasm-bindgen-cli-0.2.126))

(define-public opencode-pptx-xlsx
  (make-betteroffice-wasm "opencode-pptx-xlsx" "0.3.0"
                          "34b9e93a657158fcf3d1d1035df3202031625bdd"
                          "0bwnjsfscx2nkqm3xr8yd3sbv12hfakdn0jg4pxbzljahrp4z1pg"
                          '("pptx" "xlsx") %betteroffice-pptx-xlsx-modules wasm-bindgen-cli-0.2.126))

(define %sql-wasm-tests
  (local-file (canonicalize-path (search-path %load-path
                                  "roquix/packages/t3code/package-tests/check-sql-wasm.cjs"))))

(define-public sql-js-wasm
  (package
    (name "sql-js-wasm")
    (version "1.15.0")
    (source
     (origin
       (method url-fetch)
       (uri
        "https://codeload.github.com/sql-js/sql.js/tar.gz/2824d38946bab8b81d3000d5db8435411cb212ff")
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "0nzbi9zibikhc8d15fhcds97qxr04nlknnnj4mqp5l30prc8dbpl"))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (replace 'configure
            (lambda* (#:key inputs #:allow-other-keys)
              (setenv "EM_CACHE"
                      (string-append (getcwd) "/em-cache"))
              (mkdir-p "sqlite-src")
              (invoke "unzip"
                      (assoc-ref inputs "sqlite-amalgamation") "-d"
                      "sqlite-src")
              (copy-file (assoc-ref inputs "extension-functions")
               "sqlite-src/sqlite-amalgamation-3540000/extension-functions.c")
              (mkdir-p "cache")
              (copy-file (assoc-ref inputs "sqlite-amalgamation")
                         "cache/sqlite-amalgamation-3540000.zip")
              (copy-file (assoc-ref inputs "extension-functions")
                         "cache/extension-functions.c")
              (invoke "touch"
               "sqlite-src/sqlite-amalgamation-3540000/extension-functions.c"
               "sqlite-src/sqlite-amalgamation-3540000")
              (mkdir-p "dist")))
          (replace 'build
            (lambda _
              (invoke "make" "dist/sql-wasm.js" "dist/sql-wasm-browser.js"
                      "EMFLAGS_OPTIMIZED=-Oz -flto")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node"
                        #$%sql-wasm-tests))))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (for-each (lambda (file)
                          (install-file file
                                        (assoc-ref outputs "out")))
                        '("dist/sql-wasm.js" "dist/sql-wasm.wasm"
                          "dist/sql-wasm-browser.js"
                          "dist/sql-wasm-browser.wasm" "LICENSE")))))))
    (native-inputs (list (list "emscripten" emscripten-4)
                         (list "node" node)
                         (list "unzip" unzip)
                         (list "sqlite-amalgamation"
                               (origin
                                 (method url-fetch)
                                 (uri
                                  "https://sqlite.org/2026/sqlite-amalgamation-3540000.zip")
                                 (sha256 (base32
                                          "0kdanm3bwmy9a0g2l16dss04x23ji2i99iciygjv9ilfzsq17sb8"))))
                         (list "extension-functions"
                               (origin
                                 (method url-fetch)
                                 (uri
                                  "https://www.sqlite.org/contrib/download/extension-functions.c?get=25")
                                 (file-name "extension-functions.c")
                                 (sha256 (base32
                                          "0lj0zq7k748812m9d64x5i8k7a0l1y4hn9pp2p1fv697igz406wr"))))))
    (home-page "https://github.com/sql-js/sql.js")
    (synopsis "SQLite WebAssembly with matching JavaScript API")
    (description "This package compiles SQLite and the sql.js JavaScript API
for T3 Code's browser database viewer.")
    (license license:expat)))

(define %webp-wasm-tests
  (local-file (canonicalize-path (search-path %load-path
                                  "roquix/packages/t3code/package-tests/check-webp-wasm.cjs"))))

(define-public playwright-webp-wasm
  (package
    (name "playwright-webp-wasm")
    (version "1.64.1")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/microsoft/playwright/tar.gz/refs/tags/v"
             version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "12gh8ap142n8kb32hiz1rq0bpcz8f9xphzwyna1mqf80rmbi9wjc"))))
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
              (mkdir-p
               "utils/libwebp-wasm/.build/libwebp-3757b8afeb54e305eaef18502812a9a88b7ed662")
              (invoke "tar"
               "xf"
               (assoc-ref inputs "libwebp-source")
               "--strip-components=1"
               "-C"
               "utils/libwebp-wasm/.build/libwebp-3757b8afeb54e305eaef18502812a9a88b7ed662")
              (substitute* "utils/libwebp-wasm/build.sh"
                (("\\$\\(nproc\\)")
                 (number->string (parallel-job-count)))
                (("cat .*LICENSE.*")
                 (string-append "cat "
                                #$(file-append emscripten-4
                                               "/share/emscripten/LICENSE")
                                "\n")))))
          (replace 'build
            (lambda _
              (invoke "bash" "utils/libwebp-wasm/build.sh")))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node"
                        #$%webp-wasm-tests "packages/utils/webp"))))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (for-each (lambda (file)
                          (install-file file
                                        (assoc-ref outputs "out")))
                        (find-files "packages/utils/webp"
                                    "webp_codec\\.(js|wasm|LICENSE)$")))))))
    (native-inputs (list (list "emscripten" emscripten-4)
                         (list "cmake" cmake-minimal)
                         (list "node" node)
                         (list "libwebp-source"
                               (origin
                                 (method url-fetch)
                                 (uri
                                  "https://codeload.github.com/webmproject/libwebp/tar.gz/3757b8afeb54e305eaef18502812a9a88b7ed662")
                                 (sha256 (base32
                                          "138709iagl32xjcm6vacrhm93cnm44vv77fh397h07b6l7f4yxmd"))))))
    (home-page
     "https://github.com/microsoft/playwright/tree/v1.64.1/utils/libwebp-wasm")
    (synopsis "Source-built WebP codec for Playwright")
    (description
     "Builds Playwright's WebP codec with matching Emscripten bindings.")
    (license (list license:asl2.0 license:bsd-3))))

(define-public undici-source-archive
  (hidden-package
   (package
     (name "undici-source-archive")
     (version "7.24.8")
     (source (origin
               (method url-fetch)
               (uri (string-append "https://codeload.github.com/nodejs/undici/tar.gz/refs/tags/v" version))
               (file-name (string-append "undici-" version ".tar.gz"))
               (sha256 (base32 "0m3hydvwx3qw3xfz9gcxji3hzf0hmg6101hqwq19ikg81sdi3z9n"))))
     (build-system wasi-clang-build-system)
     (native-inputs (list node))
     (arguments
      (list #:phases
            #~(modify-phases %standard-phases
                (delete 'configure)
                (replace 'build
                  (lambda _
                    (setenv "HOME" (getcwd))
                    (for-each delete-file (find-files "lib/llhttp" "wasm\\.js$"))
                    (invoke "node" "build/wasm.js")))
                (replace 'check
                  (lambda _
                    (invoke "node" "-e"
                            "for (const name of ['llhttp-wasm','llhttp_simd-wasm']) new WebAssembly.Module(require('./lib/llhttp/'+name))")))
                (replace 'install
                  (lambda _
                    (mkdir-p #$output)
                    (invoke "npm" "pack" "--offline" "--ignore-scripts" "--pack-destination" #$output))))))
     (home-page "https://undici.nodejs.org/")
     (synopsis "Undici with its WebAssembly HTTP parser built from C")
     (description "This archive provides the Node.js HTTP client and its llhttp parser.")
     (license license:expat))))

(define-public es-module-lexer-readers
  (package
    (inherit es-module-lexer-wasm)
    (name "es-module-lexer-readers")
    (build-system gnu-build-system)
    (native-inputs (list esbuild node-lts))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (replace 'build
                 (lambda _
                   (mkdir "dist")
                   (for-each
                    (lambda (variant)
                      (copy-file "src/lexer.ts" "reader.ts")
                      (invoke "node" "-e"
                              "const fs=require('node:fs');const [file,min]=process.argv.slice(1);fs.writeFileSync('reader.ts',fs.readFileSync('reader.ts','utf8').replace('WASM_BINARY',fs.readFileSync(file).toString('base64')).replace('MINIMAL = false','MINIMAL = '+min))"
                              (string-append #$es-module-lexer-wasm (if (string-null? variant) "/lexer.wasm" "/lexer.min.wasm"))
                              (if (string-null? variant) "false" "true"))
                      (for-each
                       (lambda (format ext)
                         (invoke "esbuild" "reader.ts" "--minify" (string-append "--format=" format)
                                 (string-append "--outfile=dist/lexer" variant ext)))
                       '("esm" "cjs") '(".js" ".cjs")))
                    '("" ".minimal"))))
               (replace 'check
                 (lambda _
                   (invoke "node" "-e" "for(const p of ['./dist/lexer.cjs','./dist/lexer.minimal.cjs']){const m=require(p);m.initSync();if(m.parse(`import a from 'b'`)[0][0].n!=='b')throw Error(p)}")))
               (replace 'install
                 (lambda _ (copy-recursively "dist" #$output))))))))

(define-public (es-module-lexer-release version hash)
  (package
    (inherit es-module-lexer-wasm)
    (name "es-module-lexer")
    (version version)
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/guybedford/es-module-lexer/tar.gz/" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 hash))))
    (arguments
     (list #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               (add-after 'unpack 'prepare-emscripten #$%prepare-wasm-cache)
               (replace 'build
                 (lambda _
                   (invoke "python3"
                           #$(local-file (canonicalize-path
                                          (search-path %load-path "roquix/packages/logseq/build-module-lexer.py")))
                           #$output)))
               (replace 'check
                 (lambda _
                   (with-directory-excursion #$output
                     (invoke "node" "--input-type=module" "-e"
                             "import * as esm from './dist/lexer.js'; import * as js from './dist/lexer.asm.js'; import cjs from './dist/lexer.cjs'; for(const m of [esm,js,cjs]) { await m.init; const [imports]=m.parse('import x from \"example\"'); if(imports[0].n !== 'example') throw Error(JSON.stringify(imports)); }"))))
               (delete 'install))))
    (native-inputs (list emscripten-4 binaryen typescript-5 python node))))

(define-public office-open-xml-viewer-wasm
  (hidden-package
   (package
     (name "office-open-xml-viewer-wasm")
     (version "0.89.1")
     (source (origin
               (method git-fetch)
               (uri (git-reference
                     (url "https://github.com/yukiyokotani/office-open-xml-viewer")
                     (commit (string-append "v" version))))
               (file-name (git-file-name name version))
               (sha256 (base32 "0c13sqnvg06rmw2src598zzspmq5aa7ndgj1imfifzrccwa3lpma"))))
     (build-system cargo-wasm-bindgen-build-system)
     (arguments
      (list #:tests? #f
            #:wasm-target "web"
            #:wasm-modules
            (map (lambda (format)
                   (wasm-module #:crate (string-append format "-parser")
                                #:stem (string-append format "_parser")
                                #:destination "bindings"))
                 '("docx" "pptx" "xlsx"))))
     (native-inputs (list wasm-bindgen-cli-0.2.118))
     (inputs (cargo-inputs 'office-open-xml-viewer-wasm #:module '(roquix packages rust-crates)))
     (home-page "https://github.com/yukiyokotani/office-open-xml-viewer")
     (synopsis "WebAssembly parsers for Office Open XML")
     (description "These parsers decode Word documents, spreadsheets and slide
decks for document viewers.")
     (license license:expat))))

(define-public quickjs-wasi
  (hidden-package
   (package
     (name "quickjs-wasi")
     (version "3.6.2")
     (source (origin
               (method url-fetch)
               (uri "https://codeload.github.com/vercel-labs/quickjs-wasi/tar.gz/5a7a0eeda87c99542f8cf3095b6d61ecfa755977")
               (file-name (string-append name "-" version ".tar.gz"))
               (sha256 (base32 "1144zgyqvyayldqmgmskfv5kwhr8bhh2x5llj95i11vizmc2wfnb"))))
     (build-system wasi-clang-build-system)
     (arguments
      (list
       #:strip-binaries? #f
       #:phases
       #~(modify-phases %standard-phases
           (replace 'configure
             (lambda _
               (invoke "tar" "xf" #$(origin
                                     (method url-fetch)
                                     (uri "https://codeload.github.com/quickjs-ng/quickjs/tar.gz/6d46d07d04041b40f4f49eaa7fdebe44c314c699")
                                     (file-name "quickjs-ng.tar.gz")
                                     (sha256 (base32 "1c4c6mp448rrlmrg7cgy0cfbhmpbx5bpl91d1awq4bvdgpzz2b56")))
                       "-C" "quickjs-ng" "--strip-components=1")
               (substitute* "Makefile"
                 (("wasm32-wasip1") "wasm32-wasi")
                 (("/include/wasm32-wasi/c\\+\\+/v1") "/include/c++/v1"))
               ;; wasi-libc already declares a wrapper with a different C type.
               ;; Retain the WASI import name on the extension's direct import.
               (substitute* "extensions/crypto/crypto.c"
                 (("__wasi_random_get") "quickjs_wasi_random_get"))))
           (replace 'build
             (lambda* (#:key inputs #:allow-other-keys)
               (let ((sdk (assoc-ref inputs "wasi-clang")))
                 ;; Side modules require PIC; the SDK's static libc++ is non-PIC.
                 (mkdir-p "extensions/url/build")
                 (invoke (string-append sdk "/bin/clang++") "--target=wasm32-wasi"
                         "-std=c++20" "-fPIC" "-D_LIBCPP_BUILDING_LIBRARY"
                         "-D_LIBCPP_HAS_NO_THREADS" "-Oz" "-fno-exceptions" "-c" "-x" "c++"
                         #$(origin
                             (method url-fetch)
                             (uri "https://raw.githubusercontent.com/llvm/llvm-project/llvmorg-19.1.7/libcxx/src/string.cpp")
                             (sha256 (base32 "00ba8zlk70ibwaf99q5f83mrhq67c954kjxmjzaypi44fy0p9hbz")))
                         "-o" "extensions/url/build/string.cpp.o")
                 (apply invoke "make" "-j" (number->string (parallel-job-count))
                        (string-append "WASI_SDK=" sdk)
                        (string-append "SYSROOT=" sdk "/wasm32-wasi") "quickjs.wasm"
                        (map (lambda (ext) (string-append "extensions/" ext "/" ext ".so"))
                             '("url" "encoding" "headers" "crypto" "structured-clone"))))))
           (add-after 'build 'build-javascript
             (lambda _
               (invoke "tsc" "--noCheck" "--sourceMap" "false" "--declarationMap" "false")))
           (replace 'check
             (lambda _
               (apply invoke "node" "-e"
                      "for(const f of process.argv.slice(1))new WebAssembly.Module(require('fs').readFileSync(f))"
                      "quickjs.wasm" (find-files "extensions" "\\.so$"))))
           (replace 'install
             (lambda _
               (for-each (lambda (file) (install-file file #$output))
                         '("package.json" "README.md" "LICENSE" "quickjs.wasm"))
               (copy-recursively "dist" (string-append #$output "/dist"))
               (for-each (lambda (file)
                           (install-file file (string-append #$output "/" (dirname file))))
                         (find-files "extensions" "\\.so$")))))))
     (native-inputs (list node-lts typescript-5))
     (home-page "https://github.com/vercel-labs/quickjs-wasi")
     (synopsis "QuickJS WASI runtime and extensions")
     (description "This library embeds QuickJS with URL, cryptography, encoding,
headers and structured clone support.")
     (license license:expat))))
