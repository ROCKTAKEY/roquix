(define-module
  (roquix packages loon)
  #:use-module (guix packages)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module (guix build-system cargo)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages pkg-config))

(define-public loon
  (package
   (name "loon")
   (version "0.6.1")
   (source
    (origin
     (method git-fetch)
     (uri (git-reference
           (url "https://github.com/ecto/loon")
           (commit (string-append "v" version))))
     (file-name (git-file-name name version))
     (sha256
      (base32
       "0p2vj67ljvl143ccm9b489da4ky85sn3amp4v73l75bgqrd2bc26"))))
   (build-system cargo-build-system)
   (arguments
    (list #:install-source? #f
          #:cargo-build-flags ''("--release" "--package" "loon-cli")
          #:cargo-test-flags ''("--package" "loon-cli")
          #:cargo-install-paths ''("crates/loon-cli")
          #:phases
          #~(modify-phases %standard-phases
              (add-after 'unpack 'set-cli-version
                (lambda _
                  ;; Without Git metadata the CLI falls back to the stale
                  ;; workspace version (0.5.0) instead of the release tag.
                  (substitute* "crates/loon-cli/build.rs"
                    (("env!\\(\"CARGO_PKG_VERSION\"\\)")
                     (string-append "\"" #$version "\""))))))))
   (native-inputs (list pkg-config))
   (inputs (cons* `(,zstd "lib")
                  (cargo-inputs 'loon #:module '(roquix packages rust-crates))))
   (home-page "https://github.com/ecto/loon")
   (synopsis "A functional language with invisible types, safe ownership, and algebraic effects.")
   (description "A functional language with invisible types, safe ownership, and algebraic effects.")
   (license license:expat)))
