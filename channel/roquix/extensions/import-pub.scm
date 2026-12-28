(define-module (roquix extensions import-pub)
  #:use-module (guix import pub)
  #:use-module (guix read-print)
  #:use-module (guix scripts)
  #:use-module (guix ui)
  #:use-module (ice-9 match)
  #:export (guix-import-pub))

(define-command (guix-import-pub . args)
  (category packaging)
  (synopsis "import locked Pub dependencies from pubspec.lock")
  (define (import-lock lock group file)
    (import-pub-inputs lock group file #:yq "yq"))
  (match args
    (((or "--help" "-h"))
     (display (G_ "Usage: guix import-pub [-i CATALOG] GROUP PUBSPEC.LOCK
Print pub.dev archive definitions and fetch pinned HTTPS Git sources to hash them.

  -i, --insert=CATALOG   create a catalog or replace GROUP in it
  -h, --help             display this help and exit
  -V, --version          display version information and exit\n")))
    (((or "--version" "-V"))
     (show-version-and-exit "guix import-pub"))
    (((or "-i" "--insert") file group lock)
     (import-lock lock group file))
    ((option group lock)
     (unless (string-prefix? "--insert=" option)
       (leave (G_ "unexpected option '~a'~%") option))
     (import-lock lock group (string-drop option (string-length "--insert="))))
    ((group lock)
     (for-each (lambda (form)
                 (pretty-print-with-comments (current-output-port) form)
                 (newline) (newline))
               (import-lock lock group #f)))
    (_ (leave (G_ "expected a group and pubspec.lock file~%")))))
