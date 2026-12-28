;; Build with guix build -L channel -f tests/dart-package.scm.
(use-modules (roquix build-system dart)
             (guix gexp)
             (guix packages)
             ((guix licenses) #:prefix license:))

(package
  (name "hello")
  (version "1")
  (source (local-file (string-append (dirname (current-filename)) "/fixtures/dart")
                      #:recursive? #t))
  (build-system dart-build-system)
  (arguments
   (list #:phases
         #~(modify-phases %standard-phases
             (add-after 'strip 'run-installed-program
               (lambda _
                 (invoke (string-append #$output "/bin/hello"))
                 (unless (file-exists? "hello-ran")
                   (error "Dart snapshot did not run")))))))
  (home-page "https://example.invalid/")
  (synopsis "Test the Dart build system")
  (description "Build a standalone Dart executable with the default phases.")
  (license license:public-domain))
