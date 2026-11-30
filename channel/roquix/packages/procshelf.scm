(define-module (roquix packages procshelf)
  #:use-module (roquix build-system node)
  #:use-module (guix build-system cargo)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages node))

(define %procshelf-source
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/ROCKTAKEY/procshelf")
          (commit "v0.1.3")))
    (file-name (git-file-name "procshelf" "0.1.3"))
    (sha256
     (base32 "1svwbs4xrn5zcx60nc95kc0rlp099qgi1q6yam59xcrgm2d4fxbx"))))

(define-public procshelf
  (package
    (name "procshelf")
    (version "0.1.3")
    (source %procshelf-source)
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack 'prepare-tests
            (lambda _
              ;; Test fixtures create scripts at runtime, outside shebang patching.
              (substitute* (append (find-files "tests" "\\.rs$")
                                   (find-files "scripts" "\\.mjs$"))
                (("/bin/sh") (which "sh")))
              (substitute* "scripts/service.test.mjs"
                (("target/debug/procshelf")
                 (string-append #$output "/bin/procshelf")))))
          (add-before 'build 'install-node-inputs #$node-inputs-phase)
          (add-after 'install-node-inputs 'build-web
            (lambda* (#:key tests? #:allow-other-keys)
              ;; npm's .bin links must retain the package-relative ESM imports.
              (for-each (lambda (file)
                          (unless (symbolic-link? file)
                            (patch-shebang file)))
                        (find-files "web/node_modules" ".*"))
              (setenv "HOME" (getcwd))
              ;; Vite's Rolldown native binding uses the C++ runtime.
              (setenv "LD_LIBRARY_PATH"
                      (string-append #$gcc:lib "/lib"))
              (with-directory-excursion "web"
                (when tests?
                  (invoke "npm" "test"))
                (invoke "npm" "run" "build"))))
          (add-after 'install 'install-example
            (lambda _
              (install-file "config.example.toml"
                            (string-append #$output "/share/doc/procshelf"))))
          (add-after 'install-example 'check-installed
            (lambda* (#:key tests? #:allow-other-keys)
              (when tests?
                (invoke "node" "--test" "scripts/service.test.mjs")))))))
    (native-inputs (modify-inputs (node-inputs 'procshelf #:directory "web")
                     (prepend node bash-minimal)))
    (inputs (cargo-inputs 'procshelf #:module '(roquix packages rust-crates)))
    (home-page "https://github.com/ROCKTAKEY/procshelf")
    (synopsis "Manage commands and child processes through a web interface")
    (description
     "Procshelf manages Linux commands and their child processes from a web
interface.  It provides process startup and shutdown, bounded log viewing,
access-key authentication, and automatic reloading of TOML configuration.")
    (supported-systems '("x86_64-linux"))
    (license license:agpl3)))
