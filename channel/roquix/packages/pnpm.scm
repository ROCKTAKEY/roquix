(define-module (roquix packages pnpm)
  #:use-module (guix build-system copy)
  #:use-module (roquix build-system node)
  #:use-module (guix build-system cargo)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages check)
  #:use-module (gnu packages node)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages sqlite)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages web)
  #:use-module (gnu packages version-control))

(define-public pnpm
  (package
    (name "pnpm")
    (version "12.14.0")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/pnpm/pnpm/tar.gz/refs/tags/v"
                           version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "11kz3f1nfjcdzx00axl8wi2dbahnp8p61ip9l9i5jhsmgyr62g29"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:rust rust-1.96
      #:install-source? #f
      #:cargo-install-paths ''("pnpm/crates/cli")
      #:cargo-build-flags ''("--release" "--package" "pnpm-cli")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'use-vendored-semver
            (lambda _
              ;; Keep the fork pinned by Cargo.lock in Guix's offline vendor set.
              (substitute* "Cargo.toml"
                (("node-semver = \\{ git = [^\n]+\n") ""))))
          (add-after 'use-vendored-semver 'configure-optimization
            (lambda _
              ;; Parallelize optimization across this large CLI workspace.
              (setenv "CARGO_PROFILE_RELEASE_LTO" "thin")
              (setenv "CARGO_PROFILE_RELEASE_CODEGEN_UNITS" "16")))
          (add-after 'configure-optimization 'use-guix-shell
            (lambda _
              ;; Generated scripts and test fixtures must run in a non-FHS store.
              (substitute* (find-files "pnpm/crates" "\\.rs$")
                (("/bin/sh") (which "sh")))))
          (add-after 'unpack-rust-crates 'adjust-iterator-msrv
            (lambda _
              ;; This iterator inherits its upstream workspace MSRV but uses
              ;; APIs available in Guix's Rust 1.96.
              ;; https://docs.rs/crate/tree-sitter-iter/1.29.0/source/src/lib.rs
              (substitute* "guix-vendor/rust-tree-sitter-iter-1.29.0.tar.gz/Cargo.toml"
                (("rust-version = \"1.97.0\"")
                 "rust-version = \"1.96.0\""))))
          (add-before 'build 'prepare-loader
            (lambda _
              (with-directory-excursion "pnpm/esm-loader"
                ;; npm resolves the runtime against the imported loader catalog.
                (invoke "npm" "pkg" "set" "dependencies.enhanced-resolve=*")
                (invoke "npm" "pkg" "delete" "devDependencies"))))
          (add-after 'prepare-loader 'install-node-inputs #$node-inputs-phase)
          (add-after 'install-node-inputs 'bundle-store-loader
            (lambda _
              (invoke "patch" "-p1" "-d" "pnpm/esm-loader/node_modules/graceful-fs"
                      "-i" (string-append (getcwd)
                                          "/__patches__/graceful-fs@4.2.11.patch"))
              (invoke "esbuild" "pnpm/esm-loader/install-register.mjs"
                      "--bundle" "--minify" "--platform=node" "--format=esm"
                      "--outfile=pnpm/crates/deps-restorer/src/cas-loader.mjs.inc"
                      "--banner:js=import { createRequire as bootstrapRequire } from 'node:module'; const require = bootstrapRequire(import.meta.url);")))
          (add-before 'check 'configure-test-certificates
            (lambda _
              ;; Reqwest initializes TLS even for the local HTTP mock servers.
              (setenv "SSL_CERT_DIR" #$(file-append nss-certs "/etc/ssl/certs"))
              ;; The fallback-readlink test needs helpers from Guix's PATH.
              (substitute* "pnpm/crates/cli/src/cli_args/setup/tests.rs"
                (("\"/usr/bin:/bin\"")
                 "std::env::var_os(\"PATH\").unwrap()"))))
          (replace 'check
            (lambda* (#:key tests? #:allow-other-keys)
              ;; Handshake caches are process-global; upstream uses nextest to
              ;; isolate each test from servers reused by other tests.
              ;; https://github.com/pnpm/pnpm/blob/v12.14.0/.github/workflows/pacquet-ci.yml
              (when tests?
                (invoke "cargo" "nextest" "run" "--offline" "--release"
                        "--package" "pnpm-cli" "--lib" "--no-fail-fast"
                        "--build-jobs" (number->string (parallel-job-count))
                        "--test-threads" (number->string (parallel-job-count)))))))))
    (native-inputs
     (append (node-inputs 'pnpm-loader #:directory "pnpm/esm-loader"
                          #:lockfile "package-lock.json")
             (list (list "cargo-nextest" cargo-nextest) (list "pkg-config" pkg-config)
                   (list "node" node) (list "esbuild" esbuild) (list "git" git-minimal))))
    (inputs (append (list openssl sqlite-next)
                    (cargo-inputs 'pnpm #:module '(roquix packages rust-crates))))
    (home-page "https://pnpm.io")
    (synopsis "Fast, disk space efficient package manager")
    (description
     "pnpm manages JavaScript dependencies using a content-addressable store
and a lockfile.  It supports workspaces and shares package files between
projects.")
    (license license:expat)))

(define-public pnpm-10
  (package
    (name "pnpm")
    (version "10.32.1")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://registry.npmjs.org/pnpm/-/pnpm-" version ".tgz"))
              (sha256 (base32 "1qrky9ari1nyvi2akr59c0g0jswfad5y9n5ajfwyymcgpja3p54v"))
              (modules '((guix build utils)))
              (snippet #~(for-each delete-file (find-files "." "\\.(exe|node)$")))))
    (build-system copy-build-system)
    (arguments
     (list #:install-plan #~'(("." "lib/node_modules/pnpm/"))
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'install 'disable-update-notifier
                 (lambda _
                   (call-with-output-file "dist/pnpmrc"
                     (lambda (port) (display "update-notifier=false\n" port)))))
               (add-after 'install 'install-commands
                 (lambda _
                   (mkdir-p (string-append #$output "/bin"))
                   (for-each
                    (lambda (command)
                      (symlink (string-append "../lib/node_modules/pnpm/bin/" command ".cjs")
                               (string-append #$output "/bin/" command)))
                    '("pnpm" "pnpx")))))))
    (inputs (list node))
    (home-page "https://pnpm.io")
    (synopsis "Package manager for Node.js")
    (description "pnpm installs Node.js packages and runs package scripts.")
    (license license:expat)))
