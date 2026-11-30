(define-module (roquix packages npm)
  #:use-module (gnu packages node)
  #:use-module (guix build-system copy)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

(define-public npm-12
  (package
    (name "npm")
    (version "12.0.2")
    (source (origin
              (method url-fetch)
              (uri (string-append "https://registry.npmjs.org/npm/-/npm-" version ".tgz"))
              (sha256 (base32 "1qb4schnlvhwr90qsbdwkv6vsn3avn940wwh5rzrb8873p3qdfsx"))))
    (build-system copy-build-system)
    (arguments
     (list #:install-plan #~'(("." "lib/node_modules/npm/"))
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'install 'install-commands
                 (lambda _
                   (mkdir-p (string-append #$output "/bin"))
                   (for-each
                    (lambda (command)
                      (symlink (string-append "../lib/node_modules/npm/bin/" command "-cli.js")
                               (string-append #$output "/bin/" command)))
                    '("npm" "npx")))))))
    (inputs (list node))
    (home-page "https://github.com/npm/cli")
    (synopsis "Package manager for Node.js")
    (description "npm installs Node.js packages and runs package scripts.")
    (license license:artistic2.0)))
