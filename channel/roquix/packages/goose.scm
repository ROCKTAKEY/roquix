(define-module (roquix packages goose)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (guix git-download)
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages cmake)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages version-control)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages sqlite)
  #:use-module (gnu packages regex)
  #:use-module (gnu packages xorg))

(define-public goose-cli
  (package
    (name "goose-cli")
    (version "1.63.0")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/aaif-goose/goose")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "0hw2zqm9d91kyxkaxxpy9vhysj1flvccsh924prgpckzjl13vh9j"))))
    (build-system cargo-build-system)
    (arguments
     (list
      ;; Newer Guix rustc versions miscompile candle-core's AVX-512 VNNI
      ;; intrinsics with LLVM 21.
      #:rust rust-1.95
      #:install-source? #f
      #:parallel-tests? #f
      #:cargo-install-paths ''("crates/goose-cli")
      #:cargo-build-flags ''("--release" "--package" "goose-cli")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'adjust-cargo-manifests
            (lambda _
              ;; The pinned cudaforge checkout is in Cargo's vendor directory.
              (substitute* "Cargo.toml"
                (("^cudaforge = \\{ git = .*$") ""))
              ;; Avoid fetching models.dev/api.json on every CLI startup.
              (substitute* "crates/goose-cli/Cargo.toml"
                (("^ +\"online-model-meta\",") ""))))
          (add-after 'unpack 'setenv
            (lambda* (#:key inputs #:allow-other-keys)
              ;; NOTE: Need for test.
              ;; The full path should include the word "goose"
              ;; for test logging::tests::test_log_directory_creation.
              (setenv "GOOSE_PATH_ROOT" "/tmp/goose")
              ;; llama-cpp-sys generates bindings during the build.
              (setenv "LIBCLANG_PATH"
                      (string-append (assoc-ref inputs "clang") "/lib")))))
      #:cargo-test-flags ''("--package" "goose-cli" "--tests")))
    (inputs (cons* (list zstd "lib") sqlite oniguruma libxcb
                   (cargo-inputs 'goose-cli
                                 #:module '(roquix packages rust-crates))))
    (native-inputs (list pkg-config
                         clang-18
                         cmake-minimal
                         git-minimal
                         nss-certs-for-test))
    (supported-systems '("x86_64-linux" "aarch64-linux"))
    (home-page "https://github.com/aaif-goose/goose")
    (synopsis "AI agent CLI")
    (description "This package provides the Goose AI agent CLI.")
    (license license:asl2.0)))
