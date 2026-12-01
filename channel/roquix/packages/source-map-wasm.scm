(define-module (roquix packages source-map-wasm)
  #:use-module (guix build-system cargo)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages rust)
  #:use-module (roquix packages wasm)
  #:use-module ((roquix packages rust-crates) #:select ()))

(define* (source-map-wasm-package name version repository commit hash group
                                  prepare install license)
  (package
    (name name)
    (version version)
    (source (origin
              (method url-fetch)
              (uri (string-append "https://codeload.github.com/" repository
                                  "/tar.gz/" commit))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256 (base32 hash))))
    (build-system cargo-build-system)
    (arguments
     (list #:rust rust-1.95 #:install-source? #f
           #:cargo-build-flags ''("--release" "--target" "wasm32-unknown-unknown")
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'configure 'select-workspace #$prepare)
               (add-after 'configure 'set-wasm-sysroot
                 (lambda _
                   (setenv "RUSTFLAGS"
                           (string-append "--sysroot=" #$rust-wasm-sysroot-1.95
                                          " -C strip=debuginfo -C linker="
                                          #$(file-append lld-22 "/bin/wasm-ld")))))
               (replace 'check
                 (lambda _
                   (for-each (lambda (file)
                               (invoke "node" "-e"
                                       "new WebAssembly.Module(require('fs').readFileSync(process.argv[1]))"
                                       file))
                             (find-files "target/wasm32-unknown-unknown/release"
                                         "\\.wasm$"))))
               (replace 'install #$install))))
    (native-inputs (list (@ (gnu packages node) node) wasm-bindgen-cli-0.2.100))
    (inputs (cargo-inputs group #:module '(roquix packages rust-crates)))
    (home-page (string-append "https://github.com/" repository))
    (synopsis "WebAssembly source map parser")
    (description "This package compiles Rust source map bindings for JavaScript.")
    (license license)))

(define-public source-map-mappings-wasm
  (source-map-wasm-package
   "source-map-mappings-wasm" "0.5.0" "fitzgen/source-map-mappings"
   "197660faf3dd1167c643797a5ed62cb687482c54"
   "06z6hx0yvm58xs0snl2s5n4jq04hiji2c6j0xrmdigji4g00rdaf"
   'source-map-mappings-wasm-api
   #~(lambda _
       ;; Build the ABI crate while keeping the vendor directory at the root.
       (substitute* "Cargo.toml"
         (("quickcheck = .*") ""))
       (let ((port (open-file "Cargo.toml" "a")))
         (display "\n[workspace]\nmembers = [\"source-map-mappings-wasm-api\"]\ndefault-members = [\"source-map-mappings-wasm-api\"]\n" port)
         (close-port port)))
   #~(lambda _
       (mkdir-p #$output)
       (copy-file "target/wasm32-unknown-unknown/release/source_map_mappings_wasm_api.wasm"
                  (string-append #$output "/mappings.wasm")))
   (list license:asl2.0 license:expat)))

(define-public parcel-sourcemap-wasm
  (source-map-wasm-package
   "parcel-sourcemap-wasm" "2.1.1" "parcel-bundler/source-map"
   "a136bd6ba9f1d3cded501ae824341be0a54c5ce3"
   "0cc9yrzjq4207chgas2cn56kmbm6alr191ffmab8vspxmls51h4n"
   'parcel-sourcemap-wasm
   #~(lambda _
       (substitute* "Cargo.toml" ((", \"parcel_sourcemap_node\"") ""))
       ;; Resolve against the vendored wasm-bindgen matching the CLI.
       (delete-file "Cargo.lock"))
   #~(lambda _
       (for-each
        (lambda (target directory)
          (invoke "wasm-bindgen" "--target" target "--no-typescript"
                  "--out-dir" (string-append #$output "/" directory)
                  "target/wasm32-unknown-unknown/release/parcel_sourcemap_wasm.wasm"))
        '("nodejs" "web") '("dist-node" "dist-web")))
   license:expat))
