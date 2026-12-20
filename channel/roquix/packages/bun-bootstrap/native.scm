(define-module (roquix packages bun-bootstrap native)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (gnu packages assembly)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bison)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages gperf)
  #:use-module (gnu packages icu4c)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages python)
  #:use-module (gnu packages ruby)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages version-control)
  #:use-module (roquix packages bun-bootstrap codegen)
  #:use-module (roquix packages bun-bootstrap stages))

;; scripts/build/deps/*.ts, in the order used by fetch-cli.ts.  Keep
;; upstream's extraction, overlays and patch ordering, with fixed inputs.
(define %archives
  '(
    ("lolhtml" "oven-sh/lol-html"
     "725ce499aa9b71e38b7a2d0a9fbb6d7294a4079e"
     "0j57040fhjzw0r8jrjxplbynb1mv311cssg8fb5srm52w7dkxn5g")
    ("rust-argon2" "sru-systems/rust-argon2"
     "ed81866f163f0c7026aa6fd8388adf37242eb32a"
     "1bvvwpxmrl5n23p680sy4zcv642wyk27d76li3sgm4gi8is7jz77")
    ("picohttpparser" "h2o/picohttpparser"
     "f4d94b48b31e0abae029ebeafcfd9ca0680ede58"
     "173yvj4spjy25hkl9j73cvjs64inxh6vdxjylsvk4r9c3snkyxxx")
    ("zlib" "zlib-ng/zlib-ng"
     "12731092979c6d07f42da27da673a9f6c7b13586"
     "1mp8j9fvxiz3g5msixwv8svjxyr76ff3lmd1jfkmcjy84b8sblm0")
    ("zstd" "facebook/zstd"
     "f8745da6ff1ad1e7bab384bd1f9d742439278e99"
     "0b55bvl4jn3lzl03llfjq2sga3skjmrz4d9w22wn2pmjrzqd22sb")
    ("brotli" "google/brotli"
     "db24a98aed38a16de78cc05ca15cdd8dc2a0d92d"
     "13nnl0fibghi1xhfbqqgzfyjzv3f4s1p41qd6vrx4kf1vy2rcfqi")
    ("libdeflate" "ebiggers/libdeflate"
     "92e6a0db9fa848d742f9eb286c92afc60f2c3dda"
     "1ds4p1cqmhya09hayb6wydbmbiy8g4y6byqz7xg5lzw2960ljmmg")
    ("libarchive" "libarchive/libarchive"
     "27cbc7827172698143e440801fc0ba39ccb4f1f5"
     "14hvi5nfizg8dq5349rfzwrn6bi3gf1dq8k61v4a8vblykpq3sc1")
    ("libjpeg-turbo" "libjpeg-turbo/libjpeg-turbo"
     "c85e6b905bf237038faa936dab160ebfc5da0344"
     "0vygh8zrzvlldg5q2mda5lzxhqmyp18s8zwdminibmjy64zrl825")
    ("libspng" "randy408/libspng"
     "fb768002d4288590083a476af628e51c3f1d47cd"
     "0spqmdki9jjp9vdjz31fikgmm1xkyczk4s77d45pa2npj0r82mnn")
    ("libwebp" "webmproject/libwebp"
     "b7e29b9d75bd31422b00c2a446d49d7af06c328d"
     "1dmj8p4kg95lqay2zx0f3c0b9f0r5s1wz8ncn0didwjg8ns8kyvn")
    ("cares" "c-ares/c-ares"
     "c7a3138dcfe3bb0eaaf10c0c24c36dc66dc790ab"
     "00zyq0ladjsx7a3csj7cfh41ivlw90cxb6r2dhvh8fxj54q1psn9")
    ("hdrhistogram" "HdrHistogram/HdrHistogram_c"
     "18c7a324383dded1451d15621cd018b0048057d0"
     "0cial6c5znwjycpg6y45842r1b1axira76rgcccwki3y0v190wj2")
    ("highway" "google/highway"
     "2607d3b5b0113992fe84d3848859eae13b3b52c1"
     "098cjkvvl3yr38x05s3w4chi7q5s9yciz3yspq3f9cz0h5bp07bl")
    ("lshpack" "litespeedtech/ls-hpack"
     "cf0f70dd10b352194c97448eb5d00b4aa484f531"
     "1y7raxknjzv2jpq2249jgc6hamxd137l4jbqnm9z7xz5f7ydhf5i")
    ("lsqpack" "litespeedtech/ls-qpack"
     "91567706c41c0d97ab8dc576873ecd472d7869fa"
     "0g4lqvk0207m6npivdgjz3dbf06zw8ibr3zsnc69gqxfm5lpm3qy")
    ("mimalloc" "oven-sh/mimalloc"
     "92ef6587c57b262f6e6abf513f7776a2f8d12aeb"
     "044mqsm0rp2zvd4zbnkki89szd0cn5kwshxdvawj2sxr60bqnw0y")
    ("tinycc" "oven-sh/tinycc"
     "05f0fafaa3be31e31d7b4b5c17dc60f62c991171"
     "025w6jaylcqbbfrf1l0937jkb3hx17vl3binvngsa8r96600cxah")
    ("boringssl" "oven-sh/boringssl"
     "41bf9b59c2ebf277a7aa427e1ecad5cc80dd4d4f"
     "1pd1i7y7n7m6yhli2q0x28isj9q06dmnc62wg2nz1spifma8s0m5")
    ("lsquic" "litespeedtech/lsquic"
     "f812ceb9529e26717df78c6064a2ff648b949f3e"
     "0ggpdp4xipqbkj2mv85bpwg2iw3idibif3j6v5gd718fh45iva65")))

(define %archive-inputs
  (map (match-lambda
         ((name repo commit hash)
          (list (string-append "archive-" name)
                (origin
                  (method url-fetch)
                  (uri (string-append "https://github.com/" repo
                                      "/archive/" commit ".tar.gz"))
                  (file-name (string-append name "-" commit ".tar.gz"))
                  (sha256 (base32 hash))))))
       %archives))

(define %crates
  (delete-duplicates
   (append-map (@@ (roquix packages bun-bootstrap stages) bun-cargo-inputs)
               '(bun-1.4.4 bun-std-1.98.1)) eq?))

(define %node-headers
  (origin
    (method url-fetch)
    (uri "https://nodejs.org/dist/v26.3.0/node-v26.3.0-headers.tar.gz")
    (sha256 (base32 "0vajc24wibk9qln2mhmkkak9mm5qmhj9l4iimaqvzn5dsp2i78gw"))))

(define %webkit
  ((@@ (roquix packages bun-bootstrap stages) git-origin)
   "bun-webkit" "https://github.com/oven-sh/WebKit"
   "d6375c72affe0f70222cdcb45012b10f0bf3a9d5"
   "12v4arqih3gjz8q4xwjab6rcch4jw5a1dd00plhaqnl6b8lz07h1"))

(define bun-seed
  (package
    (inherit bun-bootstrap-codegen-1.4.4)
    (name "bun-seed")
    (native-inputs
     (append
      (package-native-inputs bun-bootstrap-codegen-1.4.4)
      `(("webkit" ,%webkit)
        ("node-headers" ,%node-headers)
        ("rustc" ,rust)
        ("cargo" ,rust "cargo")
        ("std-src" ,rust "rust-src")
        ("clang" ,clang-21)
        ("llvm" ,llvm-21)
        ("lld" ,lld-21)
        ("cmake" ,cmake-minimal)
        ("nasm" ,nasm)
        ("bison" ,bison)
        ("gperf" ,gperf)
        ("ruby" ,ruby)
        ("python" ,python-wrapper)
        ("pkg-config" ,pkg-config)
        ("git" ,git-minimal)
        ("checksums" ,((@@ (roquix packages bun-bootstrap stages)
                            bun-cargo-checksums-input) 'bun-1.4.4 %crates)))
      %archive-inputs
      ((@@ (roquix packages bun-bootstrap stages) bun-cargo-input-tuples)
       %crates)))
    (inputs (list icu4c glibc))
    (arguments
     (cons* #:strip-binaries? #f ; Ninja strips the runtime before testing it.
            (substitute-keyword-arguments (package-arguments bun-bootstrap-codegen-1.4.4)
       ((#:imported-modules modules %default-gnu-imported-modules)
        (cons* '(roquix build bun-bootstrap) '(guix build cargo-build-system)
               modules))
       ((#:phases phases)
        #~(modify-phases #$phases
            (replace 'configure
              (lambda* (#:key inputs #:allow-other-keys)
                (use-modules (roquix build bun-bootstrap))
                (define (input name) (assoc-ref inputs name))
                (define (local file) (string-append (getcwd) "/" file))
                (invoke "patch" "-p1" "-i" #$(local-file "rust-1.98.patch"))
                (substitute* "src/jsc/bindings/napi.cpp"
                  (("isfinite\\(js_number\\)") "std::isfinite(js_number)"))
                ;; Guix Clang lacks zstd debug-section compression.
                (substitute* "scripts/build/flags.ts"
                  (("-gz=zstd") "-gz=zlib"))
                (setenv "DO_NOT_TRACK" "1")
                (setenv "CMAKE_BUILD_PARALLEL_LEVEL"
                        (number->string (parallel-job-count)))
                (setenv "BUN_WEBKIT_PATH" (input "webkit"))
                (setenv "ICU_ROOT" (input "icu4c"))
                ;; The upstream link uses LLD directly, bypassing Guix's
                ;; linker wrapper and its automatic runpath handling.
                (substitute* "scripts/build/bun.ts"
                  (("\"-licudata\"")
                   (string-append "\"-L" (input "icu4c") "/lib\", "
                                  "\"-Wl,-rpath," (input "icu4c")
                                  "/lib:" (input "glibc") "/lib\", \"-licudata\"")))
                (setenv "BUN_BUILD_CACHE_DIR" (local "cache"))
                ;; fetch-cli uses the hash of a URL for the cache key.  Use
                ;; the dependency name instead and require a Guix origin.
                (substitute* "scripts/build/fetch-cli.ts"
                  (("const tarballPath = join\\(cache, .*")
                   "const tarballPath = join(cache, name + '.tar.gz');\n"))
                (mkdir-p "cache/tarballs")
                (for-each
                 (lambda (name)
                   (symlink (input (string-append "archive-" name))
                            (string-append "cache/tarballs/" name ".tar.gz")))
                 '#$(map car %archives))
                (let ((dir "cache/nodejs-headers-26.3.0"))
                  (mkdir-p dir)
                  (invoke "tar" "-xf" (input "node-headers")
                          "--strip-components=1" "-C" dir)
                  (with-directory-excursion dir
                    (delete-file-recursively "include/node/openssl")
                    (delete-file-recursively "include/node/uv")
                    (delete-file "include/node/uv.h")
                    (call-with-output-file ".identity"
                      (lambda (port) (display "26.3.0" port)))))
                (mkdir-p "llvm/bin")
                (for-each
                 (lambda (name)
                   (for-each
                    (lambda (file)
                      (let ((dest (string-append "llvm/bin/" (basename file))))
                        (unless (file-exists? dest) (symlink file dest))))
                    (find-files (string-append (input name) "/bin") ".*")))
                 '("clang" "llvm" "lld"))
                (setenv "BUN_TOOLCHAIN_LLVM" (local "llvm"))
                (setenv "CC" (local "llvm/bin/clang"))
                (setenv "CXX" (local "llvm/bin/clang++"))
                ;; Cargo's unit graph includes the standard library.  Merge
                ;; Guix's split rust-src output into a writable sysroot.
                (mkdir-p "rust/lib/rustlib")
                (mkdir-p "rust/bin")
                (symlink (string-append (input "std-src") "/lib/rustlib/src")
                         "rust/lib/rustlib/src")
                (symlink (string-append (input "rustc")
                                        "/lib/rustlib/x86_64-unknown-linux-gnu")
                         "rust/lib/rustlib/x86_64-unknown-linux-gnu")
                (call-with-output-file "rust/bin/rustc"
                  (lambda (port)
                    (format port "#!~a~%exec ~a/bin/rustc --sysroot=~a \"$@\"~%"
                            (which "sh") (input "rustc") (local "rust"))))
                (chmod "rust/bin/rustc" #o755)
                (setenv "RUSTC" (local "rust/bin/rustc"))
                (setenv "RUSTC_BOOTSTRAP" "1")
                (setenv "BUN_TOOLCHAIN_RUST" (local "rust"))
                (setenv "BUN_TOOLCHAIN_CARGO"
                        (string-append (input "cargo") "/bin/cargo"))
                (setenv "CARGO_NET_OFFLINE" "true")
                (setenv "CARGO_HOME" (local "cargo-home"))
                (mkdir-p "cargo-home")
                (install-bun-cargo-vendor #:source (input "source")
                                          #:inputs inputs
                                          #:checksums (input "checksums")
                                          #:vendor-dir "cargo-vendor")
                (call-with-output-file "cargo-home/config.toml"
                  (lambda (port)
                    (format port "[source.crates-io]
replace-with = 'local'
[source.local]
directory = '~a'~%" (local "cargo-vendor"))))
                (invoke "node" "scripts/build.ts" "--profile=release-local"
                        "--canary=off" "--lto=off" "--package-manager=npm"
                        "--configure-only" "--build-dir=build/bootstrap")))
            (replace 'check
              (lambda _
                (invoke "build/bootstrap/bun" "--version")
                (invoke "build/bootstrap/bun" "-e"
                        "const assert = require('node:assert/strict');
                         assert.equal(Bun.version, '1.4.4');
                         assert(require('node:fs').existsSync('package.json'))")))
            (replace 'install
              (lambda _
                (install-file "build/bootstrap/bun"
                              (string-append #$output "/bin")))))))))
    (license (list license:expat license:lgpl2.1))
    (supported-systems '("x86_64-linux"))
    (synopsis "Bootstrap Bun from the source distribution")
    (description "This intermediate Bun executable bootstraps the runtime
using Node.js for code generation and a local build of JavaScriptCore.")))

;; Use a fresh source tree so no generated files from the seed can leak
;; into the runtime.
(define-public bun-bootstrap-1.4.4
  (package
    (inherit bun-seed)
    (name "bun")
    (arguments
     (substitute-keyword-arguments (package-arguments bun-seed)
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-after 'install 'install-bunx
              (lambda _
                (let ((bunx (string-append #$output "/bin/bunx")))
                  (symlink "bun" bunx)
                  (invoke bunx "--help"))))))))
    (native-inputs
     (cons (list "seed" bun-seed) (package-native-inputs bun-seed)))
    (synopsis "JavaScript runtime built with a locally bootstrapped Bun")
    (description "This package builds Bun with the source-built seed of
the same version for the generators that require Bun's bundler.")))
