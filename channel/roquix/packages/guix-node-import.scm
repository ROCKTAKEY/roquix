(define-module (roquix packages guix-node-import)
  #:use-module (gnu packages package-management)
  #:use-module (gnu packages textutils)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix utils))

(define (channel-file name)
  (local-file (canonicalize-path (search-path %load-path name))))

(define-public guix-with-node-import
  (package
    (inherit guix)
    (name "guix-with-node-import")
    (source #f)
    (build-system trivial-build-system)
    (native-inputs '())
    (inputs '())
    (arguments
     (list
      #:modules '((guix build utils))
      #:builder
      #~(begin
          (use-modules (guix build utils))
          (let* ((lib (string-append #$output "/lib"))
                 (module (string-append lib "/guix/scripts/import/node-lock.scm"))
                 (dispatcher (string-append lib "/guix/scripts/import.scm"))
                 (backend (string-append lib "/guix/import/node-lock.scm"))
                 (build (string-append lib "/roquix/build/node-lock.scm"))
                 (cli (string-append #$output "/bin/guix")))
            (for-each (lambda (path) (mkdir-p (dirname path))) (list module backend build))
            (copy-file #$(channel-file "guix/scripts/import/node-lock.scm") module)
            (copy-file #$(channel-file "guix/import/node-lock.scm") backend)
            (copy-file #$(channel-file "roquix/build/node-lock.scm") build)
            (mkdir-p (string-append lib "/roquix/import"))
            (copy-file #$(channel-file "roquix/import/npm-archive.scm")
                       (string-append lib "/roquix/import/npm-archive.scm"))
            (copy-file #$(channel-file "roquix/registry-inputs.scm")
                       (string-append lib "/roquix/registry-inputs.scm"))
            (mkdir-p (string-append lib "/roquix/packages"))
            (copy-file #$(channel-file "roquix/packages/npm-registry.scm")
                       (string-append lib "/roquix/packages/npm-registry.scm"))
            (copy-file #$(channel-file "roquix/packages/node-sources.scm")
                       (string-append lib "/roquix/packages/node-sources.scm"))
            (copy-file #$(channel-file "roquix/packages/node-source-exclusions.scm")
                       (string-append lib "/roquix/packages/node-source-exclusions.scm"))
            (substitute* backend
              (("\"yq\"") (object->string #$(file-append yq "/bin/yq"))))
            (copy-file #$(file-append guix "/share/guile/site/3.0/guix/scripts/import.scm")
                       dispatcher)
            (substitute* dispatcher
              (("\"nuget\"") "\"node-lock\" \"nuget\""))
            ;; Compile the modified dispatcher so Guile cannot select the stock .go.
            (call-with-output-file "compile.scm"
              (lambda (port)
                (write `(begin
                          (use-modules (system base compile))
                          (compile-file ,dispatcher #:output-file
                                        ,(string-append lib "/guix/scripts/import.go")))
                       port)))
            (invoke #$(file-append guix "/bin/guix") "repl" "--" "compile.scm")
            (install-file #$(file-append guix "/bin/guix") (dirname cli))
            (substitute* cli
              (("^    \\(augment-load-paths!\\)\\)")
               (string-append "    (augment-load-paths!))\n"
                              "  (push! \"" lib "\" %load-path)\n"
                              "  (push! \"" lib "\" %load-compiled-path)\n")))
            (invoke cli "import" "node-lock" "--help")))))
    (synopsis "GNU Guix CLI with an npm, pnpm, and Yarn Classic lockfile importer")))
