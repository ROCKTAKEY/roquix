(define-module (roquix packages node-xyz)

  #:use-module (gnu packages vulkan)
  #:use-module (guix build-system cmake)
  #:use-module (gnu packages base)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages sqlite)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages libffi)
  #:use-module (gnu packages libevent)
  #:use-module (gnu packages xorg)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages pulseaudio)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages python)
  #:use-module (gnu packages commencement)
  #:use-module (gnu packages logging)
  #:use-module (gnu packages version-control)
  #:use-module (roquix packages rust-sources)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix utils)
  #:use-module (gnu packages web)
  #:use-module (roquix packages typescript)
  #:use-module (guix packages)
  #:use-module ((roquix packages rust-crates)
                #:select ())
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages rust)
  #:use-module (guix build-system gnu)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages node)
  #:use-module (roquix build-system node)
  #:export (locked-native-addon))

(define-public tailwindcss-oxide
  (package
    (name "tailwindcss-oxide")
    (version "4.3.3")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/tailwindlabs/tailwindcss")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256 (base32 "0gfb17wspm9q00c4rwnrhlrvwx3gjym11vkhdmp8ckkq2csxcjak"))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.95
           #:install-source? #f
           #:features ''()
           #:tests? #f
           #:cargo-build-flags ''("--release" "--package" "tailwind-oxide")
           #:cargo-test-flags ''("--package" "tailwind-oxide" "--lib")
           #:phases
           #~(modify-phases %standard-phases
               (replace 'install
                 (lambda* (#:key outputs #:allow-other-keys)
                   (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                     (mkdir-p destination)
                     (copy-file "target/release/libtailwind_oxide.so"
                                (string-append destination "/" "tailwindcss-oxide.linux-x64-gnu.node"))))))))
    (inputs (cargo-inputs 'tailwindcss-oxide #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/tailwindlabs/tailwindcss")
    (synopsis "Native library for tailwindcss-oxide")
    (description "This package builds a native library for use by Node.js applications.")
    (license license:expat)))

(define-public lightningcss-native
  (let ((commit "1d680fa14e9a089c92dc0929f869d6757ae91c30")
        (revision "0"))
    (package
      (name "lightningcss-native")
      (version (git-version "1.33.0" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/parcel-bundler/lightningcss")
               (commit commit)))
         (file-name (git-file-name name version))
         (sha256 (base32 "0kp087hg9nd9x0kqrjb2sp937wxgb0p2x8355w8cmwss76v3fx62"))))
      (build-system cargo-build-system)
      (arguments
       (list #:rust rust-1.95
             #:install-source? #f
             #:features ''()
             #:tests? #f
             #:cargo-build-flags ''("--release" "--package" "lightningcss_node")
             #:cargo-test-flags ''("--package" "lightningcss_node" "--lib")
             #:phases
             #~(modify-phases %standard-phases
                 (replace 'install
                   (lambda* (#:key outputs #:allow-other-keys)
                     (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                       (mkdir-p destination)
                       (copy-file "target/release/liblightningcss_node.so"
                                  (string-append destination "/" "lightningcss.linux-x64-gnu.node"))))))))
      (inputs (cargo-inputs 'lightningcss-native #:module '(roquix packages rust-crates)))
      (home-page "https://github.com/parcel-bundler/lightningcss")
      (synopsis "Native library for lightningcss-native")
      (description "This package builds a native library for use by Node.js applications.")
      (license license:mpl2.0))))

(define (esbuild-release version hash)
  (hidden-package
   (package
     (inherit esbuild)
     (version version)
     (source
      (origin
        (inherit (package-source esbuild))
        (method url-fetch)
        (uri (string-append "https://codeload.github.com/evanw/esbuild/tar.gz/refs/tags/v" version))
        (file-name (string-append "esbuild-" version ".tar.gz"))
        (sha256 (base32 hash)))))))

(define-public esbuild-0.15.14
  (esbuild-release "0.15.14" "0xihj6qgkdgnvcr03ky3swqr446n5p93kp8021ww02426skjqkd7"))

(define-public esbuild-0.18.20
  (esbuild-release "0.18.20" "0vx89490k3lqbrcjxa7kx6spg64xb641ymg60cxk9n81vn1241zl"))

(define-public esbuild-0.25.12
  (esbuild-release "0.25.12" "1d5arkh37ihgsr2hmcv40lmllqby8mqqqi97ygkbv3p68916x9gc"))

(define-public esbuild-0.27.3
  (esbuild-release "0.27.3" "0qavpc2rfd8g7p0rc0zbhgsirmq96b4c9gr1i56d4ijb21q61m85"))

(define-public esbuild-0.28.1
  (let ((commit "bb9db84c02433fbe37b3509f53f9f3e3cc48725e")
        (revision "0"))
    (hidden-package
      (package
        (inherit esbuild)
        (version (git-version "0.28.1" revision commit))
        (source
          (origin
            (method url-fetch)
            (uri (string-append "https://codeload.github.com/evanw/esbuild/tar.gz/" commit))
            (file-name (string-append "esbuild-" version ".tar.gz"))
            (sha256 (base32 "08b9phrcx60qqab9yvrw81j4qlsvs1zc15w0a5q724809z9q6gdb"))
            (modules '((guix build utils)))
            (snippet '(delete-file-recursively "npm"))))))))

(define-public lightningcss-native-1.30
  (hidden-package
   (package
     (inherit lightningcss-native)
     (version "1.30.1")
     (source
      (origin
        (method url-fetch)
        (uri (string-append "https://codeload.github.com/parcel-bundler/lightningcss/tar.gz/refs/tags/v"
                            version))
        (file-name (string-append "lightningcss-" version ".tar.gz"))
        (sha256 (base32 "1zmpnsj8xh172981wc7m6zcsk34wyi9npwv4rx995mfqy0z9qk13"))))
     (inputs (cargo-inputs 'lightningcss-native-1.30 #:module '(roquix packages rust-crates))))))

(define-public lightningcss-native-1.32
  (let ((commit "7f8a861bdee476fe90c89a8badeb3fd33a99c51a")
        (revision "0"))
    (hidden-package
     (package
       (inherit lightningcss-native)
       (name "lightningcss-native")
       (version (git-version "1.32.0" revision commit))
       (source
        (origin
          (method git-fetch)
          (uri (git-reference
                (url "https://github.com/parcel-bundler/lightningcss")
                (commit commit)))
          (file-name (git-file-name name version))
          (sha256 (base32 "164a5caxghy3xfqw6z0vdd003pbpc4vmba8hgdvaw9hvyq237816"))))
       (inputs (cargo-inputs 'lightningcss-native-1.32 #:module '(roquix packages rust-crates)))
       (synopsis "Native library for lightningcss-native-1.32")))))

(define* (native-extension name version repository tag hash crate library file
                           #:key configure)
  (hidden-package
   (package
     (name name)
     (version version)
     (source
      (origin
        (method git-fetch)
        (uri (git-reference (url repository) (commit tag)))
        (file-name (git-file-name name version))
        (sha256 (base32 hash))))
     (build-system cargo-build-system)
     (inputs (cargo-inputs (string->symbol (string-append name "-" version))
                           #:module '(roquix packages rust-crates)))
     (native-inputs (list cmake-minimal python))
     (arguments
      (list
       #:rust rust-1.96
       #:install-source? #f
       #:cargo-build-flags (list 'quote (list "--locked" "--release" "-p" crate))
       #:phases
       #~(modify-phases %standard-phases
           (add-before 'configure 'preserve-lockfile
             (lambda _
               (rename-file "Cargo.lock" "upstream.lock")))
           (add-after 'configure 'configure-extension
             (lambda _
               (rename-file "upstream.lock" "Cargo.lock")
               ;; Guix verifies each crate origin and supplies checksum stubs.
               (substitute* "Cargo.lock" (("^checksum = .*") ""))
               (setenv "CC" "gcc")
               (setenv "CXX" "g++")
               #$(or configure #~#t)))
           (replace 'check
             (lambda _
               (invoke "readelf" "-h" (string-append "target/release/" #$library))))
           (replace 'install
             (lambda _
               (mkdir-p (string-append #$output "/lib"))
               (copy-file (string-append "target/release/" #$library)
                          (string-append #$output "/lib/" #$file)))))))
     (home-page repository)
     (synopsis "Native binding for Node.js")
     (description "This package builds the Node.js binding from its upstream Rust sources.")
     (license license:expat))))

(define-public rolldown-native-1.0.1
  (native-extension
   "rolldown-native" "1.0.1"
   "https://github.com/rolldown/rolldown" "v1.0.1"
   "1h2rb3iqmm9r0f1cykqnjgypckm1a5akz1s2a6xm4ndrrs3zqvnq"
   "rolldown_binding" "librolldown_binding.so" "rolldown-binding.linux-x64-gnu.node"
   #:configure #~(begin (setenv "RUSTFLAGS" "--cfg tokio_unstable")
                        (setenv "WORKSPACE_DIR" (getcwd)))))

(define-public oxc-parser-native-0.127.0
  (native-extension
   "oxc-parser-native" "0.127.0"
   "https://github.com/oxc-project/oxc" "crates_v0.127.0"
   "0wxg3wnyk3l1m1y0bscygyj6pqhf0ahbna2c7w9790rzf461cm6l"
   "oxc_parser_napi" "liboxc_parser_napi.so" "parser.linux-x64-gnu.node"))

(define-public oxc-resolver-native-11.19.1
  (native-extension
   "oxc-resolver-native" "11.19.1"
   "https://github.com/oxc-project/oxc-resolver" "v11.19.1"
   "0f83yp67969dwhczzvx1c5blq0d052hy6vbldibpqd7981wa63qp"
   "oxc_resolver_napi" "liboxc_resolver_napi.so" "resolver.linux-x64-gnu.node"))

(define-public rolldown-native-1.1.3
  (package
    (name "rolldown-native")
    (version "1.1.3")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/rolldown/rolldown")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256 (base32 "168f9hhjlhfa1rrsbxf6nnnx4v7l9pi5cc1rqwixw974b6d9v8sq"))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.96
           #:install-source? #f
           #:features ''()
           #:tests? #f
           #:cargo-build-flags ''("--release" "--package" "rolldown_binding" "--ignore-rust-version")
           #:cargo-test-flags ''("--package" "rolldown_binding" "--lib")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'configure-source-build
                 (lambda _
                   (setenv "RUSTC_BOOTSTRAP" "1")
                   (setenv "RUSTFLAGS" "--cfg tokio_unstable")
                   (setenv "WORKSPACE_DIR" (getcwd))))
               (replace 'install
                 (lambda* (#:key outputs #:allow-other-keys)
                   (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                     (mkdir-p destination)
                     (copy-file "target/release/librolldown_binding.so"
                                (string-append destination "/" "rolldown-binding.linux-x64-gnu.node"))))))))
    (native-inputs (list cmake-minimal))
    (inputs (cargo-inputs 'rolldown-native-1.1.3 #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/rolldown/rolldown")
    (synopsis "Native library for rolldown-native-1.1.3")
    (description "This package builds a native library for use by Node.js applications.")
    (license license:expat)))

(define-public rolldown-native-1.2.13
  (hidden-package
    (package
      (inherit rolldown-native-1.1.3)
      (name "rolldown-native")
      (version "1.2.13")
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/rolldown/rolldown")
               (commit (string-append "v" version))))
         (file-name (git-file-name name version))
         (sha256 (base32 "0s071kjb0l512lpnr32ranx6f1vl58bm5hcb49d3m5hflv2ky7al"))))
      (arguments
       (substitute-keyword-arguments (package-arguments rolldown-native-1.1.3)
         ((#:phases phases)
          #~(modify-phases #$phases
              (add-after 'unpack-rust-crates 'enable-existing-compiler-api
                (lambda _
                  ;; Rust 1.96 provides bit_width behind its feature gate.
                  (substitute* "guix-vendor/rust-oxc-ecmascript-0.153.0.tar.gz/src/lib.rs"
                    (("^//! Methods defined")
                     "#![feature(uint_bit_width)]\n//! Methods defined"))))))))
      (inputs (cargo-inputs 'rolldown-native-1.2.13 #:module '(roquix packages rust-crates)))
      (synopsis "Native library for rolldown-native-1.2.13"))))

(define-public rollup-bootstrap-native
  (package
    (name "rollup-bootstrap-native")
    (version "4.62.5")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/rollup/rollup")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256 (base32 "0x9wmqyi24ljlkgwyzh62dk9rs4bqpi48gajphiccvy4k59483zf"))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.95
           #:install-source? #f
           #:features ''()
           #:tests? #f
           #:cargo-build-flags ''("--release" "--package" "bindings_napi")
           #:cargo-test-flags ''("--package" "bindings_napi" "--lib")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'enter-library
                 (lambda _ (chdir "rust")))
               (replace 'install
                 (lambda* (#:key outputs #:allow-other-keys)
                   (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                     (mkdir-p destination)
                     (copy-file "target/release/libbindings_napi.so"
                                (string-append destination "/" "rollup.linux-x64-gnu.node"))))))))
    (native-inputs (list cmake-minimal))
    (inputs (cargo-inputs 'rollup-bootstrap-native #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/rollup/rollup")
    (synopsis "Native library for rollup-bootstrap-native")
    (description "This package builds a native library for use by Node.js applications.")
    (license license:expat)))

(define-public node-pty-source
  (origin
    (method url-fetch)
    (uri
     "https://codeload.github.com/microsoft/node-pty/tar.gz/refs/tags/v1.1.0")
    (file-name "node-pty-1.1.0.tar.gz")
    (sha256 (base32 "0zc4gbsf8ij8sigadrjlncjsz5nn21cdjirshs3kvg4zzkviqd92"))))

(define-public rollup-native-4.63
  (package
    (inherit rollup-bootstrap-native)
    (name "rollup-native")
    (version "4.63.1")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/rollup/rollup")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "1lvgqrsw2w17qh50kak5pf33v8z3k3w9752k1mrxbmh3l8s6118y"))))
    (inputs (cargo-inputs 'rollup-native-4.63
                          #:module '(roquix packages rust-crates)))
    (synopsis "Native library for rollup-native-4.63")))

;; Match npm's gitHead, rather than assuming the Git tag includes the npm release.
;; https://registry.npmjs.org/@ff-labs/fff-node/0.11.0
(define-public fff-native
  (let ((commit "95fd777c2529fc7b4d7572dabff64cc07268f2c5")
        (revision "0"))
    (package
      (name "fff-native")
      (version (git-version "0.11.0" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/dmtrKovalenko/fff")
               (commit commit)))
         (file-name (git-file-name name version))
         (sha256 (base32 "0328ax710slk577addgp2ravibixkqkqksmiab2yrfg4sayyya0r"))))
      (build-system cargo-build-system)
      (arguments
       (list #:rust rust-1.95
             #:install-source? #f
             #:features ''()
             #:tests? #t
             #:cargo-build-flags ''("--release" "--package" "fff-c")
             #:cargo-test-flags ''("--package" "fff-c" "--lib")
             #:phases
             #~(modify-phases %standard-phases
                 (replace 'install
                   (lambda* (#:key outputs #:allow-other-keys)
                     (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                       (mkdir-p destination)
                       (copy-file "target/release/libfff_c.so"
                                  (string-append destination "/" "libfff_c.so"))))))))
      (inputs (cargo-inputs 'fff-native #:module '(roquix packages rust-crates)))
      (home-page "https://github.com/dmtrKovalenko/fff")
      (synopsis "Native library for fff-native")
      (description "This package builds a native library for use by Node.js applications.")
      (license license:expat))))

(define-public node-ffi-rs-native
  (let ((commit "d93e1748d68f5f688e9d57cb8efa8e4007ac29f4")
        (revision "0"))
    (package
      (name "node-ffi-rs-native")
      (version (git-version "1.3.7" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/zhangyuang/node-ffi-rs")
               (commit commit)))
         (file-name (git-file-name name version))
         (sha256 (base32 "0n7ayim16ipd4bxbmfxrg753i4r5idn8s3p4rn748n4hz9k20k05"))))
      (build-system cargo-build-system)
      (arguments
       (list #:rust rust-1.95
             #:install-source? #f
             #:features ''("libffi-sys/system")
             #:tests? #f
             #:cargo-build-flags ''("--release" "--package" "ffi-rs")
             #:cargo-test-flags ''("--package" "ffi-rs" "--lib")
             #:phases
             #~(modify-phases %standard-phases
                 (replace 'install
                   (lambda* (#:key outputs #:allow-other-keys)
                     (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                       (mkdir-p destination)
                       (copy-file "target/release/libffi_rs.so"
                                  (string-append destination "/" "ffi-rs.linux-x64-gnu.node"))))))))
      ;; Use Guix's source-built libffi rather than the crate's FHS configure script.
      (inputs (cons libffi
                    (cargo-inputs 'node-ffi-rs-native #:module '(roquix packages rust-crates))))
      (home-page "https://github.com/zhangyuang/node-ffi-rs")
      (synopsis "Native library for node-ffi-rs-native")
      (description "This package builds a native library for use by Node.js applications.")
      (license license:expat))))

(define-public napi-rs-keyring-native
  (let ((commit "e46be75c3ba8d5fde6b88a17c6153b87ffe4b946")
        (revision "0"))
    (package
      (name "napi-rs-keyring-native")
      (version (git-version "1.3.0" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/Brooooooklyn/keyring-node")
               (commit commit)))
         (file-name (git-file-name name version))
         (sha256 (base32 "07ydj3pddw2kqps06sxmgvxfnfx167w4f3h9wmaf5z0i8pq8bxdz"))))
      (build-system cargo-build-system)
      (arguments
       (list #:rust rust-1.95
             #:install-source? #f
             #:features ''()
             #:tests? #f
             #:cargo-build-flags ''("--release" "--package" "napi-keyring")
             #:cargo-test-flags ''("--package" "napi-keyring" "--lib")
             #:phases
             #~(modify-phases %standard-phases
                 (replace 'install
                   (lambda* (#:key outputs #:allow-other-keys)
                     (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                       (mkdir-p destination)
                       (copy-file "target/release/libnapi_keyring.so"
                                  (string-append destination "/" "keyring.linux-x64-gnu.node"))))))))
      (inputs (cargo-inputs 'napi-rs-keyring-native #:module '(roquix packages rust-crates)))
      (home-page "https://github.com/Brooooooklyn/keyring-node")
      (synopsis "Native library for napi-rs-keyring-native")
      (description "This package builds a native library for use by Node.js applications.")
      (license license:expat))))

(define-public napi-rs-keyring-native-2.1
  (hidden-package
   (package
     (inherit napi-rs-keyring-native)
     (version "2.1.2")
     (source
      (origin
        (method url-fetch)
        (uri (string-append "https://codeload.github.com/Brooooooklyn/keyring-node/tar.gz/v"
                            version))
        (file-name (string-append "keyring-node-" version ".tar.gz"))
        (sha256 (base32 "17dzihfwzkf94fq7df4rj0zinl74jmmihlk3khhp6jijvx8a8qdl"))))
     (arguments (substitute-keyword-arguments (package-arguments napi-rs-keyring-native)
                  ((#:rust _) rust-1.96)))
     (inputs (cargo-inputs 'napi-rs-keyring-native-2.1
                           #:module '(roquix packages rust-crates))))))

(define-public xa11y-native
  (let ((commit "16c66b73b1e5dc946ff0f6d05051f7f988872f1a")
        (revision "0"))
    (package
      (name "xa11y-native")
      (version (git-version "0.15.4" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/xa11y/xa11y")
               (commit commit)))
         (file-name (git-file-name name version))
         (sha256 (base32 "0q66m5xyncz3c36rjv45jp768dwd9k9b45kh0psxkyad7f4dmasp"))))
      (build-system cargo-build-system)
      (arguments
       (list #:rust rust-1.95
             #:install-source? #f
             #:features ''()
             #:tests? #f
             #:cargo-build-flags ''("--release" "--package" "xa11y-js")
             #:cargo-test-flags ''("--package" "xa11y-js" "--lib")
             #:phases
             #~(modify-phases %standard-phases
                 (add-after 'unpack 'enter-library
                   (lambda _ (chdir "xa11y-js")))
                 (replace 'install
                   (lambda* (#:key outputs #:allow-other-keys)
                     (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                       (mkdir-p destination)
                       (copy-file "target/release/libxa11y_js.so"
                                  (string-append destination "/" "xa11y.linux-x64-gnu.node"))))))))
      (native-inputs (list pkg-config))
      (inputs (cons libxkbcommon
                    (cargo-inputs 'xa11y-native #:module '(roquix packages rust-crates))))
      (home-page "https://github.com/xa11y/xa11y")
      (synopsis "Native library for xa11y-native")
      (description "This package builds a native library for use by Node.js applications.")
      (license license:expat))))

(define-public vite-plus-native
  (package
    (name "vite-plus-native")
    (version "1.9.0")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/voidzero-dev/vite-plus/tar.gz/v" version))
              (file-name (string-append "t3code-" name "-" version ".tar.gz"))
              (sha256 (base32 "0qddq4mlzskmlr9nzzh9s7dxb0zhz1qdc3ly41n0ffnidwf1i2i3"))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.96
           #:install-source? #f
           #:features ''("rolldown" "oxc-node")
           #:tests? #f
           #:cargo-build-flags ''("--release" "--package" "vite-plus-cli" "--ignore-rust-version")
           #:cargo-test-flags ''("--package" "vite-plus-cli" "--lib")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack-rust-crates 'prepare-component-sources
                 (lambda _
                   ;; Vite Task's unpublished members omit version requirements,
                   ;; so cargo package cannot normalize them into registry crates.
                   ;; Keep its workspace separate to preserve inherited manifests.
                   ;; https://github.com/voidzero-dev/vite-task/blob/69ff9fcbde1bff9ec05b733dddcd86972cbc9eb9/crates/fspy/Cargo.toml
                   (rename-file "guix-vendor/vite-plus-rolldown.tar.gz" "rolldown")
                   (rename-file "guix-vendor/vite-task.tar.gz" "../vite-task")
                   (rename-file "guix-vendor/oxc-node.tar.gz" "oxc-node")
                   (invoke "node" "packages/tools/src/patch-oxc-node.ts")
                   (substitute* "Cargo.toml"
                     (("^([a-z_]+) = \\{ git = \"https://github.com/voidzero-dev/vite-task.git\", rev = \"[^\"]+\" \\}"
                       _ name)
                      (string-append name " = { path = \"../vite-task/crates/"
                                     name "\" }")))
                   (substitute* "../vite-task/Cargo.toml"
                     (("git = \"https://github.com/polachok/passfd\", rev = \"[^\"]+\"")
                      "version = \"0.2.0\"")
                     (("git = \"https://github.com/rust-vmm/seccompiler\", rev = \"[^\"]+\"")
                      "version = \"0.5.0\""))
                   ;; Rust 1.96 exposes C variadics behind a feature gate and
                   ;; names VaList's extraction method arg instead of next_arg.
                   ;; https://github.com/rust-lang/rust/blob/1.96.0/library/core/src/ffi/va_list.rs
                   (let ((preload "../vite-task/crates/fspy_preload_unix/src"))
                     (substitute* (string-append preload "/lib.rs")
                       (("^// Compile")
                        "#![feature(c_variadic)]\n\n// Compile"))
                     (substitute* (find-files preload "\\.rs$")
                       (("\\.next_arg")
                        ".arg")))
                   ;; Artifact dependencies and tracked proc-macro inputs still
                   ;; require gated features, as in upstream's nightly build.
                   (setenv "RUSTC_BOOTSTRAP" "1")
                   (setenv "WORKSPACE_DIR"
                           (string-append (getcwd) "/rolldown"))
                   (setenv "RUSTFLAGS" "--cfg tokio_unstable -Zcrate-attr=feature(isolate_most_least_significant_one,result_option_map_or_default)")))
               (add-after 'unpack-rust-crates 'enable-integer-bit-width
                 (lambda _
                   ;; Oxc uses an API still gated in Guix's Rust 1.96.
                   ;; https://github.com/rust-lang/rust/issues/142326
                   (substitute* "guix-vendor/rust-oxc-ecmascript-0.160.0.tar.gz/src/lib.rs"
                     (("^//! Methods defined")
                      "#![feature(uint_bit_width)]\n//! Methods defined"))))
               (add-after 'configure 'enable-artifact-dependencies
                 (lambda _
                   (let ((port (open-file ".cargo/config" "a")))
                     (display "\n[unstable]\nbindeps = true\n" port)
                     (close-port port))))
               (replace 'install
                 (lambda* (#:key outputs #:allow-other-keys)
                   (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                     (mkdir-p destination)
                     (copy-file "target/release/libvite_plus_cli.so"
                                (string-append destination "/" "vite-plus.linux-x64-gnu.node"))))))))
    (native-inputs (list cmake-minimal node pkg-config))
    (inputs (append (list (list zstd "lib")
                          sqlite
                          rust-rolldown-workspace-7b6091d
                          rust-vite-task-workspace-69ff9fc
                          rust-oxc-node-workspace-9030d29)
                    (cargo-inputs 'vite-plus-native #:module '(roquix packages rust-crates))))
    (home-page "https://github.com/voidzero-dev/vite-plus")
    (synopsis "Native library for vite-plus-native")
    (description "This package builds a native library for use by Node.js applications.")
    (license license:expat)))

(define-public oxc-transform-react-native
  (let ((commit "dfbc0d1ea752f021ba4a68e4703b3a9031082a46")
        (revision "0"))
    (package
      (name "oxc-transform-react-native")
      (version (git-version "0.152.0" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
               (url "https://github.com/oxc-project/oxc")
               (commit commit)))
         (file-name (git-file-name name version))
         (sha256 (base32 "0j9yl4yw9j236dfn8qdmbd19rn76rqj6vsvgi4wyvfi743r7yn84"))))
      (build-system cargo-build-system)
      (arguments
       (list #:rust rust-1.96
             #:install-source? #f
             #:features ''()
             #:tests? #f
             #:cargo-build-flags ''("--release" "--package" "oxc_transform_react_napi")
             #:cargo-test-flags ''("--package" "oxc_transform_react_napi" "--lib")
             #:phases
             #~(modify-phases %standard-phases
                 (replace 'install
                   (lambda* (#:key outputs #:allow-other-keys)
                     (let ((destination (string-append (assoc-ref outputs "out") "/lib")))
                       (mkdir-p destination)
                       (copy-file "target/release/liboxc_transform_react_napi.so"
                                  (string-append destination "/" "transform-react.linux-x64-gnu.node"))))))))
      (inputs (cargo-inputs 'oxc-transform-react-native #:module '(roquix packages rust-crates)))
      (home-page "https://github.com/oxc-project/oxc")
      (synopsis "Native library for oxc-transform-react-native")
      (description "This package builds a native library for use by Node.js applications.")
      (license license:expat))))

(define-public oxc-transform-react-native-0.156
  (package
    (inherit oxc-transform-react-native)
    (version "0.156.0")
    (source (origin
              (method url-fetch)
              (uri "https://codeload.github.com/oxc-project/oxc/tar.gz/75efdca4747c4ad9b252542743098d4894f8005b")
              (file-name (string-append "oxc-" version ".tar.gz"))
              (sha256 (base32 "1fm1q5xl2gwqjvkff5hsdpw4p95r6wj108cwi7y83m1i803ill5a"))))
    (arguments
     (substitute-keyword-arguments (package-arguments oxc-transform-react-native)
       ((#:cargo-build-flags flags)
        `(cons "--ignore-rust-version" ,flags))
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-before 'build 'enable-rust-1.96-features
              (lambda _
                (setenv "RUSTC_BOOTSTRAP" "1")
                (setenv "RUSTFLAGS" "-Zcrate-attr=feature(uint_bit_width,isolate_most_least_significant_one)")))))))
    (inputs (cargo-inputs 'oxc-transform-react-native-0.156
                          #:module '(roquix packages rust-crates)))))

(define-public oxc-transform-react-native-0.164
  (package
    (inherit oxc-transform-react-native-0.156)
    (version "0.164.0")
    (source (origin
              (method url-fetch)
              (uri "https://codeload.github.com/oxc-project/oxc/tar.gz/949033f39bff1314a434fd988df05c039f16fd1a")
              (file-name (string-append "oxc-" version ".tar.gz"))
              (sha256 (base32 "0b0i1cwb7ywzp1qb6dadr1ci0pqghr9k6lsb3dml9n2d1qih10jr"))))
    (arguments
     (substitute-keyword-arguments (package-arguments oxc-transform-react-native-0.156)
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-after 'enable-rust-1.96-features 'enable-rust-1.98-features
              (lambda _
                (setenv "RUSTFLAGS"
                        (string-append (getenv "RUSTFLAGS")
                                       " -Zcrate-attr=feature(result_option_map_or_default,strip_circumfix)"))))))))
    (inputs (cargo-inputs 'oxc-transform-react-native-0.164
                          #:module '(roquix packages rust-crates)))))

(define-public esbuild-0.28.2
  (package
    (inherit esbuild)
    (version "0.28.2")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/evanw/esbuild/tar.gz/refs/tags/v"
             version))
       (file-name (string-append "esbuild-" version ".tar.gz"))
       (sha256
        (base32 "1y4bqplmvgha9sybqdix3bydr1lhxwl8fpq6cc19y79nk7w6409h"))))))

(define-public install-node-pty-runtime
  #~(lambda* (#:key outputs #:allow-other-keys)
      (let ((directory (string-append (assoc-ref outputs "out") "/npm")))
        (apply invoke #$(file-append esbuild-0.28.2 "/bin/esbuild")
               (string-append "--outdir=" directory "/lib") "--outbase=src"
               "--platform=node" "--format=cjs"
               (filter (lambda (file) (not (string-suffix? ".d.ts" file)))
                       (find-files "src" "\\.ts$")))
        (for-each (lambda (path)
                    (copy-recursively path (string-append directory "/" path)))
                  '("typings" "scripts" "README.md" "LICENSE" "package.json"))
        (install-file (string-append (assoc-ref outputs "out") "/pty.node")
                      (string-append directory "/build/Release")))))

(define-public rollup-native-4.64
  (package
    (inherit rollup-bootstrap-native)
    (name "rollup-native")
    (version "4.64.3")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/rollup/rollup/tar.gz/refs/tags/v"
             version))
       (file-name (string-append "rollup-" version ".tar.gz"))
       (sha256
        (base32 "0h93vm8z64fxg0fkj4wnj70xvm0bq169dw0v6446lv2i6xwhrz3r"))))
    (arguments (substitute-keyword-arguments (package-arguments rollup-bootstrap-native)
                 ((#:rust _) rust-1.96)))
    (inputs (cargo-inputs 'rollup-native-4.64
                          #:module '(roquix packages rust-crates)))))

(define (locked-native-version base name version repository hash)
  (package
    (inherit base)
    (name name)
    (version version)
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/" repository "/tar.gz/v" version))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 hash))))
    (inputs (cargo-inputs (string->symbol name) #:module '(roquix packages rust-crates)))))

(define-public rollup-native-4.67.5
  (package
    (inherit (locked-native-version rollup-bootstrap-native "rollup-native-4.67.5" "4.67.5" "rollup/rollup"
                                "02s7fwmq4acrg5d6fjbpssrlx99blxb4vdv2vww61w8pw5zh0blg"))
    (arguments
     (substitute-keyword-arguments (package-arguments rollup-bootstrap-native)
       ((#:rust _) rust)
       ((#:cargo-build-flags _) ''("--release" "--package" "bindings_napi" "--ignore-rust-version"))
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-before 'build 'configure-compiler
              (lambda _
                (setenv "RUSTC_BOOTSTRAP" "1")
                (setenv "RUSTFLAGS" "--cfg tokio_unstable")
                (setenv "WORKSPACE_DIR" (getcwd))
                (setenv "CARGO_PROFILE_RELEASE_LTO" "false")
                (setenv "CARGO_PROFILE_RELEASE_CODEGEN_UNITS" "16")))))))))

(define-public tailwindcss-oxide-4.3.0
  (locked-native-version tailwindcss-oxide "tailwindcss-oxide-4.3.0" "4.3.0" "tailwindlabs/tailwindcss"
                     "1p4byxrckjlnp27ha2cx1vg8q6q2giw1s11ahqc3gppwhx2mk5f7"))

(define-public rollup-native-4.68
  (package
    (inherit rollup-bootstrap-native)
    (name "rollup-native")
    (version "4.68.0")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/rollup/rollup/tar.gz/refs/tags/v"
             version))
       (file-name (string-append "rollup-" version ".tar.gz"))
       (sha256
        (base32 "1bd05wi176lpj4hfkpmpg6lygzb6y1mhvh05k1ddz23piavi8jvs"))))
    (inputs (cargo-inputs 'rollup-native-4.68
                          #:module '(roquix packages rust-crates)))))

(define-public rolldown-native-1.2.16
  (package
    (inherit rolldown-native-1.1.3)
    (name "rolldown-native")
    (version "1.2.16")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/rolldown/rolldown/tar.gz/refs/tags/v"
             version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "1l653vcf0nxby7v0vviiicsp5b1dyx8lvgpshb0s19fbxpngvbjc"))))
    (arguments
     (substitute-keyword-arguments (package-arguments rolldown-native-1.1.3)
       ((#:phases phases)
        #~(modify-phases #$phases
            (add-after 'unpack-rust-crates 'enable-compiler-features
              (lambda _
                (substitute* "guix-vendor/rust-globstar-0.0.6.tar.gz/src/engine/segment/wild.rs"
                  (("todo.isolate_lowest_one\\(\\)")
                   "(todo & todo.wrapping_neg())"))
                (substitute* "guix-vendor/rust-oxc-ecmascript-0.156.0.tar.gz/src/lib.rs"
                  (("^//! Methods defined")
                   "#![feature(uint_bit_width)]
//! Methods defined"))))))))
    (inputs (cargo-inputs 'rolldown-1.2.16
                          #:module '(roquix packages rust-crates)))))

(define-public tailwindcss-oxide-4.2.2
  (package
    (inherit tailwindcss-oxide)
    (version "4.2.2")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/tailwindlabs/tailwindcss/tar.gz/refs/tags/v"
             version))
       (file-name (string-append "tailwindcss-" version ".tar.gz"))
       (sha256
        (base32 "0ixiyp5xjyczv2nhfh9hz3lrn9zf30s5d4ym70v8hmjz27l3dzxq"))))
    (inputs (cargo-inputs 'tailwindcss-oxide-4.2.2
                          #:module '(roquix packages rust-crates)))))

(define-public tailwindcss-oxide-4.3.5
  (package
    (inherit tailwindcss-oxide)
    (version "4.3.5")
    (source
     (origin
       (method url-fetch)
       (uri (string-append
             "https://codeload.github.com/tailwindlabs/tailwindcss/tar.gz/refs/tags/v"
             version))
       (file-name (string-append "tailwindcss-" version ".tar.gz"))
       (sha256
        (base32 "0dlxyvxsrql3h352rb96kildch4l6saim7vh224yn7yyjyrc3hlb"))))
    (inputs (cargo-inputs 'tailwindcss-oxide-4.3.5
                          #:module '(roquix packages rust-crates)))))

(define (koffi-distribution version revision hash binary-package? esbuild)
  (package
    (name (if binary-package? "koffi-linux-x64" "koffi"))
    (version version)
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/Koromix/rygel/tar.gz/"
             revision))
       (file-name (string-append "rygel-koffi-" version ".tar.gz"))
       (sha256
        (base32 hash))))
    (build-system gnu-build-system)
    (native-inputs (list node cmake-minimal esbuild git-minimal))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (delete 'configure)
          (replace 'build
            (lambda _
              (use-modules (ice-9 textual-ports))
              (setenv "ESBUILD_BINARY_PATH"
                      (which "esbuild"))
              (with-directory-excursion "src/koffi"
                (invoke "node" "../cnoke/cnoke.js" "--release"))
              (install-file "bin/Koffi/linux_x64/koffi.node"
                            "artifacts/linux_x64")
              ;; Give the upstream packager the local build instead of its QEMU farm.
              (let* ((script "src/koffi/tools/brew.js")
                     (text (call-with-input-file script
                             get-string-all))
                     (start (string-contains text
                             "    console.log('>> Checking build archives"))
                     (end (string-contains text
                           "    console.log('>> Clean up previous packages")))
                (call-with-output-file script
                  (lambda (port)
                    (display (substring text 0 start) port)
                    (display
                     "    const artifacts = [{package:'linux-x64', build:root_dir+'/artifacts/linux_x64'}];
    const packages = [];
"
                     port)
                    (display (substring text end) port)))
                (substitute* script
                  (("^main\\(\\);")
                   "script_dir = import.meta.dirname; root_dir = process.cwd(); await build();")
                  (("const MONOLITH = false;")
                   #$(if binary-package? "const MONOLITH = false;"
                         "const MONOLITH = true;"))
                  (("console.log\\('>> Test binary install'\\);")
                   "return true;")))
              (invoke "node" "src/koffi/tools/brew.js")))
          (replace 'check
            (lambda _
              (invoke "node" "-e" "require(process.argv[1])"
                      #$(if binary-package?
                            "./bin/Koffi/packages/@koromix/koffi-linux-x64"
                            "./bin/Koffi/packages/koffi"))))
          (replace 'install
            (lambda _
              (copy-recursively #$(if binary-package?
                                   "bin/Koffi/packages/@koromix/koffi-linux-x64"
                                   "bin/Koffi/packages/koffi")
                                #$output))))))
    (supported-systems '("x86_64-linux"))
    (home-page "https://koffi.dev/")
    (synopsis "Foreign function interface for Node.js")
    (description
     "Koffi provides native foreign function calls from JavaScript.")
    (license license:expat)))

(define (github-tag-archive repository version hash)
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/" repository
                        "/tar.gz/refs/tags/v" version))
    (file-name (string-append (basename repository) "-" version ".tar.gz"))
    (sha256 (base32 hash))))

(define* (locked-native-addon name version source result #:key build-phase install-phase (extra-native-inputs '())
                              headers
                              (runtime node) (libraries (list libuv libx11 libxrandr libxtst libxt))
                              (home-page-url "https://github.com/Vencord/Vesktop")
                              (addon-license license:gpl3+))
  (package
    (name name)
    (version version)
    (source source)
    (build-system gnu-build-system)
    (arguments
     (list #:tests? #f
           #:phases
           #~(modify-phases %standard-phases
               (replace 'configure
                 (lambda _
                   (#$unpack-node-archive #$(or headers (node-archive 'node-build-tools "node-addon-api-8.9.0.tgz"))
                                         "node_modules/node-addon-api")))
               (replace 'build
                 #$(or build-phase
                       #~(lambda _
                           (setenv "CC" "gcc")
                           (setenv "HOME" (getcwd))
                           (invoke "node" #$(file-append runtime "/lib/node_modules/npm/node_modules/node-gyp/bin/node-gyp.js")
                                   "rebuild" (string-append "--nodedir=" #$runtime)))))
               (replace 'install
                 #$(or install-phase
                       #~(lambda _
                           (mkdir-p #$output)
                           (copy-file #$result (string-append #$output "/addon.node"))))))))
    (native-inputs
     (let ((tools (list runtime python-minimal gcc-toolchain-15 cmake-minimal pkg-config)))
       (if (pair? extra-native-inputs)
           (append (map (lambda (tool) (list (package-name tool) tool)) tools)
                   extra-native-inputs)
           tools)))
    (inputs libraries)
    (home-page home-page-url)
    (synopsis "Native binding for the locked Node.js module")
    (description "Build the native binding used by the matching locked npm package.")
    (license addon-license)))

(define-public venmic
  (let ((sources
         (list
          (list "rohrkabel"
                (github-tag-archive "Curve/rohrkabel" "13.2.0"
                                    "19kc3aj6sh1mfcg6mfxxqd3fyz3xnfqh2mxvpqzjg23rjpg9p9jh"))
          (list "ereignis"
                (github-tag-archive "Curve/ereignis" "6.3.0"
                                    "0jf3kx9hmq0c1aq8vqa9z9i1sjvp507pkd0wpfc4bbqhpb6ib6p8"))
          (list "coco"
                (github-tag-archive "Curve/coco" "4.7.2"
                                    "0hiwvcjfnfg03p2h555kzkypdllx48a0hj1d48xn15vgf16ini2r"))
          (list "channel"
                (github-tag-archive "Curve/channel" "4.0.0"
                                    "01rnkgid1yb1s0cnj1fazshsplzfiwrlmyxp6z548bkk4xy6l10n"))
          (list "glaze"
                (github-tag-archive "stephenberry/glaze" "7.9.1"
                                    "1qra9qxd2fsb00x1dbibyqq1z3zxwic61l1m5ikpalvg4y8y7pnn"))
          (list "PackageProject"
                (github-tag-archive "TheLartians/PackageProject.cmake" "1.13.0"
                                    "0id5yxsg2rxpxiy9zpjg7lya35c7k92p2dzflmli96gl5xyly4id"))))
       (cpm
         (origin
           (method url-fetch)
           (uri "https://github.com/cpm-cmake/CPM.cmake/releases/download/v0.43.1/CPM.cmake")
           (sha256 (base32 "0d19dk7960n41q5pyqnail9w635kr90za57bwxymsqp95h8gqh0w")))))
    (locked-native-addon
     "venmic" "7.2.5"
     (github-tag-archive "Vencord/venmic" "7.2.5"
                         "191nv2lwikg5qyd7z3bwyjijq2559j8fx3b4xm5b7kyvhfhmi915")
     "addon.node"
     #:extra-native-inputs sources
     #:libraries (list spdlog pipewire pulseaudio)
     #:addon-license license:mpl2.0
     #:build-phase
     #~(lambda* (#:key inputs #:allow-other-keys)
         (define venmic ".")
         (define names '#$(map car sources))
         (for-each (lambda (name)
                     (mkdir name)
                     (invoke "tar" "xf" (assoc-ref inputs name)
                             "-C" name "--strip-components=1"))
                   names)
         (for-each (lambda (dir)
                     (let ((bootstrap (string-append dir "/cmake/cpm.cmake")))
                       (when (file-exists? bootstrap)
                         (copy-file #+cpm bootstrap))))
                   (cons venmic names))
         (apply invoke "cmake" "-S" venmic "-B" "venmic-build"
                "-Dvenmic_addon=ON" "-Dvenmic_prefer_remote=OFF"
                "-DCMAKE_JS_VERSION=1" "-DCMAKE_BUILD_TYPE=Release"
                (string-append "-DCMAKE_JS_INC=" #+node "/include/node;"
                               (getcwd) "/node_modules/node-addon-api")
                (map (lambda (name)
                       (string-append "-DCPM_" name "_SOURCE=" (getcwd) "/" name))
                     names))
         (invoke "cmake" "--build" "venmic-build" "--parallel"
                 (number->string (min 4 (parallel-job-count))))
         (copy-file "venmic-build/addon/venmic-addon.node" "addon.node")))))

(define-public rollup-dist
  (package
    (inherit rollup-native-4.63)
    (name "rollup-dist")
    (build-system node-lock-build-system)
    (inputs '())
    (native-inputs (node-inputs 'rollup-build))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (replace 'build
            (lambda _
              (invoke "npm" "run" "build:js:node")
              (copy-file #$(file-append rollup-native-4.63 "/lib/rollup.linux-x64-gnu.node") "dist/rollup.linux-x64-gnu.node")))
          (replace 'check
            (lambda _ (invoke "node" "dist/bin/rollup" "--version")))
          (replace 'install
            (lambda _
              (mkdir-p #$output)
              (invoke "npm" "pack" "--offline" "--ignore-scripts"
                      "--pack-destination" #$output)
              (call-with-output-file (string-append #$output "/references")
                (lambda (port) (display #$(file-append rollup-native-4.63 "/lib/rollup.linux-x64-gnu.node") port))))))))))

(define-public uiohook-napi-native
  (locked-native-addon
   "uiohook-napi" "1.5.5"
   (origin
     (method git-fetch)
     (uri (git-reference
           (url "https://github.com/SnosMe/uiohook-napi")
           (commit "12c8575d594fa389165329a179e75852b608a44e")
           (recursive? #t)))
     (file-name "uiohook-napi-1.5.5-checkout")
     (sha256 (base32 "1clijq5scwjs40ccr9ldzhjn88rpr87cjmc6k28lkj8hhd23d8dc"))
     (modules '((guix build utils)))
     (snippet #~(with-directory-excursion "libuiohook"
                  (invoke #$(file-append patch "/bin/patch") "-p1" "-i"
                          "../src/libuiohook.patch"))))
   "build/Release/uiohook_napi.node"
   #:install-phase
   #~(lambda* (#:key outputs #:allow-other-keys)
       (let* ((out (assoc-ref outputs "out"))
              (directory (string-append out "/npm"))
              (prebuild (string-append directory "/prebuilds/linux-x64")))
         (invoke #$(file-append typescript-5 "/bin/tsc") "--noCheck" "--outDir"
                 (string-append directory "/dist"))
         (for-each (lambda (path) (install-file path directory))
                   '("package.json" "LICENSE" "README.md"))
         (mkdir-p prebuild)
         (copy-file "build/Release/uiohook_napi.node" (string-append out "/addon.node"))
         (copy-file "build/Release/uiohook_napi.node"
                    (string-append prebuild "/uiohook-napi.node"))))
   #:addon-license license:expat))

(define-public koffi-3.1.1
  (koffi-distribution "3.1.1" "31d8e3b36e59b00bd762cc067edd1a6874341c28"
                      "1zlgnsg82xzj58hvba9s4a38if8cf9xbmr52d9fmhzqqyhyrn69f"
                      #f esbuild-0.28.1))

(define-public koffi-linux-x64-3.3.6
  (koffi-distribution "3.3.6" "1a894d9e1d5041c25d4cd31c93a345a5a77cb1a2"
                      "0m5q8jqk55dq4s5dhzpfv7p81ww8v6mp1zk0fxyar1xps8fmdyyc"
                      #t esbuild-0.28.2))

(define-public koffi-linux-x64-3.3.8
  (koffi-distribution "3.3.8" "fd5d52f9afbeaf081d133c852876718ff19a2234"
                      "0sf7v87kgqh7rjwrfzgqlq6rl33ldkac4403h01nj9axnkqpacix"
                      #t esbuild-0.28.2))

(define-public parcel-watcher-native
  (locked-native-addon
   "parcel-watcher" "2.5.6"
  (origin
    (method url-fetch)
    (uri "https://codeload.github.com/parcel-bundler/watcher/tar.gz/8926bb8b281733bbfcaf69bb4e62ab7a1431c42a")
    (file-name "parcel-watcher-2.5.6.tar.gz")
    (sha256 (base32 "1pn4hws6h9chin94fypmkgxyhz68s9ny2ck2rh3q1rpprcynzc36")))
   "build/Release/watcher.node"
   #:headers (node-archive 'node-build-tools "node-addon-api-7.1.1.tgz")
   #:runtime node-lts #:libraries '()
   #:home-page-url "https://github.com/parcel-bundler/watcher"
   #:addon-license license:expat))

(define-public game-detection-native
  (let ((version "0.1.0-alpha.1"))
    (locked-native-addon
     "game-detection" version
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/Vencord/GameDetection/tar.gz/refs/tags/v"
                           version))
       (file-name (string-append "game-detection-" version ".tar.gz"))
       (sha256 (base32 "0fwnqqji0i2rfr4aa22rq7rd0xryndv6gdbcn5hckxh25v3cjkj0")))
     "build/Release/rpc_native.node")))

(define-public transcribe-cpp
  (package
    (name "transcribe-cpp")
    (version "0.4.1")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/handy-computer/transcribe.cpp")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256 (base32 "0ifxg4v3hq1gm75ld6rf4p9axakjc8jyvacy798x7yqlza4i7sdp"))))
    (build-system cmake-build-system)
    (arguments
     (list #:configure-flags
           #~(list "-DSKBUILD=ON" "-DTRANSCRIBE_VULKAN=ON"
                   "-DTRANSCRIBE_GGML_BACKEND_DL=ON" "-DTRANSCRIBE_X86_CONSERVATIVE=ON")
           #:tests? #f ; the upstream native provider target omits the test programs
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'configure 'set-provider-lane
                 (lambda _ (setenv "TRANSCRIBE_WHEEL_LANE" "cpu-vulkan")))
               (replace 'install
                 (lambda _ (invoke "cmake" "--install" "." "--component" "wheel"))))))
    (native-inputs (list shaderc spirv-headers))
    (inputs (list vulkan-headers vulkan-loader))
    (home-page "https://github.com/handy-computer/transcribe.cpp")
    (synopsis "Speech transcription library with CPU and Vulkan backends")
    (description "This library runs speech recognition models locally using ggml.")
    (license license:expat)))

(define-public transcribe-cpp-0.6
  (package
    (inherit transcribe-cpp)
    (version "0.6.0")
    (source
     (origin
       (inherit (package-source transcribe-cpp))
       (uri (git-reference
             (url "https://github.com/handy-computer/transcribe.cpp")
             (commit (string-append "v" version))))
       (file-name (git-file-name "transcribe-cpp" version))
       (sha256 (base32 "0xnyy0b1xifgpzxfvphsra18k5d8sgychqhawynq8hhi8l0q250k"))))))


(define-public logseq-rsapi-native
  (package
    (name "logseq-rsapi-native")
    (version "0.0.92")
    (source (origin
              (method url-fetch)
              (uri "https://codeload.github.com/logseq/rsapi/tar.gz/0162b98aaec78aa991cdbca2e070816c6acd189a")
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 "0fwddil0m56cpwdzdxylfayw4cdqmlj4pxmi4m87sis4a7yp7fnp"))))
    (build-system cargo-build-system)
    (arguments
     (list #:cargo-build-flags ''("--release" "--package" "rsapi")
           #:install-source? #f
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'remove-stable-feature-gates
                 (lambda _
                   (substitute* '("rsapi-impl/src/lib.rs" "packages/rsapi/src/lib.rs")
                     (("^#!\\[feature.*") ""))))
               (replace 'check
                 (lambda _
                   (copy-file "target/release/librsapi.so" "rsapi.linux-x64-gnu.node")
                   (invoke "node" "-e" "require('./rsapi.linux-x64-gnu.node')")))
               (replace 'install
                 (lambda _
                   (mkdir-p (string-append #$output "/lib"))
                   (copy-file "target/release/librsapi.so"
                              (string-append #$output "/lib/rsapi.linux-x64-gnu.node")))))))
    (native-inputs (list node-lts))
    (inputs (cargo-inputs 'logseq-rsapi-native #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/logseq/rsapi")
    (synopsis "Native file synchronization bindings for Logseq")
    (description "This package provides Logseq's Rust bindings for Node.js.")
    (license license:agpl3)))

(define (logseq-native-bindings group version repo commit hash bindings subdirectory license)
  (package
    (name (symbol->string group))
    (version version)
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/" repo "/tar.gz/" commit))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 hash))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust (if (memq group '(logseq-lightningcss-bindings logseq-swc-bindings)) rust-1.81 rust)
           #:install-source? #f
           #:phases
           #~(modify-phases %standard-phases
               (replace 'build
                 (lambda _
                   #$@(if (string=? subdirectory ".") '()
                            (list #~(setenv "CONFIG_SHELL" (which "sh"))
                                  #~(setenv "MAKEFLAGS" (string-append "SHELL=" (which "sh")))
                                  #~(substitute* (find-files "guix-vendor" "^(configure|Makefile.in|.*[.]sh)$")
                                      (("(^|[^[:alnum:]_./-])/bin/sh" _ prefix)
                                       (string-append prefix (which "sh"))))
                                  #~(substitute* "bindings/Cargo.lock"
                                      (("^checksum = .*") ""))))
                   (apply invoke "cargo" "build" "--offline" "--release"
                          "--manifest-path" (string-append #$subdirectory "/Cargo.toml")
                          "--target-dir" "target"
                          (apply append (map (lambda (binding) (list "-p" (car binding)))
                                      '#$bindings)))))
               (replace 'check
                 (lambda _
                   (for-each
                    (lambda (binding)
                      (let ((file (string-append (cadr binding) ".linux-x64-gnu.node")))
                        (copy-file (string-append "target/release/lib"
                                                  (string-map (lambda (c) (if (char=? c #\-) #\_ c))
                                                              (car binding)) ".so") file)
                        (invoke "node" "-e" "require('./'+process.argv[1])" file)))
                    '#$bindings)))
               (replace 'install
                 (lambda _
                   (for-each (lambda (file) (install-file file (string-append #$output "/lib")))
                             (find-files "." "\\.linux-x64-gnu\\.node$")))))))
    (native-inputs (list node-lts))
    (inputs (cargo-inputs group #:module '(roquix packages rust-crates)))
    (home-page (string-append "https://github.com/" repo))
    (synopsis "Rust Node.js bindings used to build Logseq")
    (description "This package compiles the native bindings for the locked Node.js dependency.")
    (license license)))

(define-public logseq-parcel-bindings
  (logseq-native-bindings 'logseq-parcel-bindings "2.8.3" "parcel-bundler/parcel"
   "349a6caf40ec8abb6a49fcae0765f8f8deb2073d"
   "1nn5mn5glb35dmxs3hn5i3mk839sfgprf0lqbn0mlc167yrzjpih"
   '(("parcel-fs-search" "fs-search") ("parcel-hash" "parcel-hash") ("parcel-image" "parcel-image") ("parcel-js-swc-napi" "parcel-swc")) "." license:expat))

(define-public logseq-lightningcss-bindings
  (logseq-native-bindings 'logseq-lightningcss-bindings "1.19.0" "parcel-bundler/lightningcss"
   "05c23f1269321d4b072f6264a5c9cb6edd8a02bb"
   "182q89wpirg9jwfswqaqml5i0lkw1qh18pkxcz0cgdx0gs6cfxr3"
   '(("lightningcss_node" "lightningcss")) "." license:mpl2.0))

(define-public logseq-swc-bindings
  (logseq-native-bindings 'logseq-swc-bindings "1.3.102" "swc-project/swc"
   "cc328ea0166aaca31876ec606db938ad7202a0e4"
   "0xlwyz6rqqvjwx3ypsizhdb1h35pamhn3sxfw8vc50scz1cd1xx4"
   '(("binding_core_node" "swc")) "bindings" license:asl2.0))

(define-public logseq-sourcemap-bindings
  (logseq-native-bindings 'logseq-sourcemap-bindings "2.1.1" "parcel-bundler/source-map"
   "a136bd6ba9f1d3cded501ae824341be0a54c5ce3"
   "0cc9yrzjq4207chgas2cn56kmbm6alr191ffmab8vspxmls51h4n"
   '(("parcel_sourcemap_node" "index")) "." license:expat))

(define* (native-library name
                         version
                         repository
                         commit
                         hash
                         directory
                         member
                         library
                         filename
                         #:key (tests? #f)
                         (rust rust-1.95)
                         (features '())
                         (license-value license:expat))
  (package
    (name name)
    (version version)
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/" repository
                           "/tar.gz/" commit))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 hash))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:rust rust
      #:install-source? #f
      #:features `',features
      ;; Node-API addons need a Node host. Runtime APIs are exercised by
      ;; the application's check-installed phase; build tools run during its build.
      #:tests? tests?
      #:cargo-build-flags `'("--release" "--package"
                             ,member)
      #:cargo-test-flags `'("--package" ,member "--lib")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'enter-library
            (lambda _
              (chdir #$directory)))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (let ((destination (string-append (assoc-ref outputs "out")
                                                "/lib")))
                (mkdir-p destination)
                (copy-file #$(string-append "target/release/" library)
                           (string-append destination "/"
                                          #$filename))))))))
    (inputs (cargo-inputs (string->symbol name)
                          #:module '(roquix packages rust-crates)))
    (home-page (string-append "https://github.com/" repository))
    (synopsis "Native library built with Cargo")
    (description
     "This package builds a native library from Rust source for use by host applications.")
    (license license-value)))

(define-public cua-driver-sdk
  (hidden-package
   (let ((base (native-library
                "cua-driver-sdk" "0.38.0" "trycua/cua" "cua-driver-rs-v0.38.0"
                "0mq1vji2adwf3ya5mq9qmmr715f88sddg7qmb5c621gpbba77jn3"
                "libs/cua-driver/rust" "cua-driver-sdk" "libcua_driver_sdk.so"
                "libcua_driver_sdk.so" #:features '("portal-input") #:rust rust-1.96)))
     (package
       (inherit base)
       (native-inputs (list pkg-config cmake-minimal))
       (inputs (modify-inputs (package-inputs base)
                 (prepend (list zstd "lib") libx11 libxi libxtst libxkbcommon wayland openssl dbus)))))))

(define-public uniffi-runtime-napi
  (hidden-package
   (let ((base (native-library "uniffi-runtime-napi" "0.31.0-3" "jhugman/uniffi-bindgen-react-native"
                   "0.31.0-3" "091l94ca9pa3ylpkqvgx1x625vg9nbpyn6y4lqq95h9mmzn964md"
                   "." "uniffi-runtime-napi" "libuniffi_runtime_napi.so"
                   "uniffi-runtime-napi.linux-x64-gnu.node"
                   #:rust rust-1.96
                   #:license-value license:mpl2.0)))
     (package
       (inherit base)
       (arguments
        (substitute-keyword-arguments (package-arguments base)
          ((#:phases phases)
           #~(modify-phases #$phases
               (add-after 'unpack 'use-system-libffi
                 (lambda _
                   (substitute* "runtimes/core/Cargo.toml"
                     (("libffi-sys = \"4.0\"")
                      "libffi-sys = { version = \"4.0\", features = [\"system\"] }"))))))))
       (inputs (modify-inputs (package-inputs base) (prepend libffi)))))))

(define-public cua-driver-node-runtime
  (hidden-package
   (package
     (inherit uniffi-runtime-napi)
     (name "cua-driver-node-runtime")
     ;; Buffer ownership changes from Cua Driver 0.38.0's
     ;; libs/cua-driver/scripts/build-node-runtime.mjs.
     (source
      (origin
        (inherit (package-source uniffi-runtime-napi))
        (patches (list (search-path %load-path
                                    "roquix/packages/cua/cua-electron-buffers.patch"))))))))
