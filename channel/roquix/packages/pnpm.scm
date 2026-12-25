(define-module (roquix packages pnpm)
  #:use-module (roquix build-system node)
  #:use-module (guix build-system cargo)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages check)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages node)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages rust)
  #:use-module (gnu packages sqlite)
  #:use-module (gnu packages tls)
  #:use-module (gnu packages web)
  #:use-module (gnu packages version-control))

(define dashmap-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/pnpm/dashmap/tar.gz/"
                        "4401b5c0b2626266dd5d5a9202677bca8b53e57a"))
    (file-name "dashmap-4401b5c.tar.gz")
    (sha256
     (base32 "182m4xq42cfmacja4zrsnba9d3svzfiizm1jfvfmbqxbps6qz0jk"))))

(define libsql-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/pnpm/libsql/tar.gz/"
                        "f1163c94b50cb45670496caf9154436bfefa4625"))
    (file-name "libsql-f1163c9.tar.gz")
    (sha256
     (base32 "1aniiq4ii42c1pjk85caiiw1rbkyplrk65pmam3irh04xm99wnji"))))

(define node-semver-source
  (origin
    (method url-fetch)
    (uri (string-append "https://codeload.github.com/pnpm/node-semver-rs/tar.gz/"
                        "35c62d50b64e4a945d578c0b1687f0f5dc8dd209"))
    (file-name "node-semver-rs-35c62d5.tar.gz")
    (sha256
     (base32 "198m3qy3yrbd7j55bzg09j7ba5wb5jbjr5pw791cg7nqp57kzxg4"))))

(define-public pnpm
  (package
    (name "pnpm")
    (version "12.31.0")
    (source
     (origin
       (method url-fetch)
       (uri (string-append "https://codeload.github.com/pnpm/pnpm/tar.gz/refs/tags/v"
                           version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256 (base32 "1s4dvmba78iwz8c3fafhyzqc5r1d9qhj1r7w82avpjw851wn60av"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:rust rust-1.98
      #:install-source? #f
      #:cargo-install-paths ''("pnpm/crates/cli")
      #:cargo-build-flags ''("--release" "--package" "pnpm-cli")
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'unpack-cargo-patches
            (lambda _
              ;; Keep the forks pinned by Cargo.lock outside the workspace so
              ;; libsql's crates inherit their own workspace metadata.
              (mkdir "../dashmap")
              (invoke "tar" "xf" #$dashmap-source "-C" "../dashmap"
                      "--strip-components=1")
              (mkdir "../libsql")
              (invoke "tar" "xf" #$libsql-source "-C" "../libsql"
                      "--strip-components=1")
              (mkdir "../node-semver")
              (invoke "tar" "xf" #$node-semver-source "-C" "../node-semver"
                      "--strip-components=1")
              (substitute* "Cargo.toml"
                (("^dashmap = [{] git = .*")
                 "dashmap = { path = \"../dashmap\" }\n")
                (("^libsql = [{] git = .*")
                 "libsql = { path = \"../libsql/libsql\" }\n")
                (("^node-semver = [{] git = .*")
                 "node-semver = { path = \"../node-semver\" }\n"))))
          (add-after 'unpack-cargo-patches 'configure-optimization
            (lambda _
              ;; Parallelize optimization across this large CLI workspace.
              (setenv "CARGO_PROFILE_RELEASE_LTO" "thin")
              (setenv "CARGO_PROFILE_RELEASE_CODEGEN_UNITS" "16")))
          (add-after 'configure-optimization 'use-guix-shell
            (lambda _
              ;; Generated scripts and test fixtures must run in a non-FHS store.
              (substitute* (find-files "pnpm/crates" "\\.rs$")
                (("/bin/sh") (which "sh")))))
          (add-after 'unpack 'disable-update-notifier-by-default
            (lambda _
              ;; Guix manages upgrades.  Keep updateNotifier available as an
              ;; opt-in without contacting the registry for it by default.
              (invoke "sed" "-i"
                      "/updateNotifier`:/,/pub update_notifier:/s/default = true/default = false/"
                      "pnpm/crates/config/src/settings.rs")))
          (add-after 'unpack-rust-crates 'adjust-cargo-util-schemas-msrv
            (lambda _
              ;; This crate inherits Cargo's workspace compiler requirement.
              (substitute* "guix-vendor/rust-cargo-util-schemas-0.16.0.tar.gz/Cargo.toml"
                (("rust-version = \"1.99\"")
                 "rust-version = \"1.98\""))))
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
                                          "/.config/pnpm/patches/graceful-fs.patch"))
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
              ;; https://github.com/pnpm/pnpm/blob/v12.31.0/.github/workflows/pacquet-ci.yml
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
    (inputs (append (list openssl sqlite-next (list zstd "lib"))
                    (cargo-inputs 'pnpm #:module '(roquix packages rust-crates))))
    (home-page "https://pnpm.io")
    (synopsis "Fast, disk space efficient package manager")
    (description
     "pnpm manages JavaScript dependencies using a content-addressable store
and a lockfile.  It supports workspaces and shares package files between
projects.")
    (license license:expat)))
