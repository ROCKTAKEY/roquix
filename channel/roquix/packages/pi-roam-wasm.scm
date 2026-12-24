(define-module (roquix packages pi-roam-wasm)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages node-xyz)
  #:use-module (gnu packages rust)
  #:use-module (guix build-system cargo)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (roquix packages wasm)
  #:use-module (roquix packages zig-bootstrap)
  #:use-module (roquix packages zig-packages))

(define-public pi-images
  (package
    (name "pi-images")
    (version "0.1.1")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/earendil-works/pi-images/tar.gz/refs/tags/v" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "13ffn0qzqrm9fn5nm5qiszxw858kwbd15zs0ajqfkyjk6jc19yv8"))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.95
           #:install-source? #f
           #:cargo-build-flags ''("--release" "--target" "wasm32-unknown-unknown" "-p" "pi-images")
           #:cargo-test-flags ''("-p" "pi-images" "--lib")
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'build 'configure-wasm-target
                 (lambda _
                   (setenv "RUSTFLAGS" (string-append "--sysroot=" #$rust-wasm-sysroot-1.95
                                                     " -C linker=" #$(file-append lld-22 "/bin/wasm-ld")))))
               (add-before 'check 'use-host-target
                 (lambda _ (unsetenv "RUSTFLAGS")))
               (replace 'install
                 (lambda _
                   (substitute* "tsconfig.json"
                     ((".*\"types\":.*") ""))
                   (invoke "tsc" "-p" "tsconfig.json" "--noCheck")
                   (copy-recursively "dist" (string-append #$output "/dist"))
                   (for-each (lambda (file) (install-file file #$output))
                             '("package.json" "LICENSE" "THIRD-PARTY.md"))
                   (copy-file "target/wasm32-unknown-unknown/release/pi_images.wasm"
                              (string-append #$output "/pi-images.wasm")))))))
    (native-inputs (list node-typescript lld-22 rust-wasm-sysroot-1.95))
    (inputs (cargo-inputs 'pi-images #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/earendil-works/pi-images")
    (synopsis "WebAssembly image processing for Pi")
    (description "Pi Images decodes, resizes and encodes images in WebAssembly.")
    (license license:expat)))

(define-public pi-roam-photon
  (package
    (inherit photon-wasm)
    (name "pi-roam-photon")
    (arguments
     (substitute-keyword-arguments (package-arguments photon-wasm)
       ((#:phases phases)
        #~(modify-phases #$phases
            (replace 'install
              (lambda _
                (invoke "wasm-bindgen" "--target" "web" "--out-dir" #$output
                        "target/wasm32-unknown-unknown/release/photon_rs.wasm")))))))))

(define-public pi-roam-ghostty
  (package
    (name "pi-roam-ghostty")
    (version "1.0.1")
    (source
     (origin
       (method url-fetch)
       (uri "https://codeload.github.com/ghostty-org/ghostty/tar.gz/108cacb17ed8990840cd14abfce43d8ed8503ca1")
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "0nbimmy10apcddn0jf35z16iv782k7qj3xnpy0wgn5fbc8z6s9rc"))))
    (build-system gnu-build-system)
    (native-inputs (list zig-0.17))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (replace 'configure
            (lambda _
              (setenv "HOME" (getenv "TMPDIR"))
              (mkdir "guix-deps")
              (with-directory-excursion "guix-deps"
                (copy-file "../build.zig.zon" "build.zig.zon")
                (call-with-output-file "build.zig" (lambda (port) #t))
                (for-each
                 (lambda (archive)
                   (symlink archive "input.tar.gz")
                   (invoke "zig" "fetch" "--save=guix_input" "./input.tar.gz")
                   (delete-file "input.tar.gz"))
                 (list #$@(lookup-zig-inputs 't3code))))))
          (replace 'build
            (lambda _
              (invoke "zig" "build" "--system" "guix-deps/zig-pkg"
                      "-Demit-lib-vt" "-Dtarget=wasm32-freestanding"
                      "-Doptimize=ReleaseSmall" "-Dstrip=true"
                      "-Dlib-version-string=1.0.1")))
          (delete 'check)
          (replace 'install
            (lambda _ (install-file "zig-out/bin/ghostty-vt.wasm" #$output))))))
    (home-page "https://ghostty.org/")
    (synopsis "Ghostty terminal library for Pi Roam")
    (description "This WebAssembly build of libghostty-vt provides terminal emulation.")
    (license license:expat)))
