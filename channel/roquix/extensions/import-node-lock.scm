(define-module (roquix extensions import-node-lock)
  #:use-module (guix ui)
  #:use-module (guix scripts)
  #:use-module (guix read-print)
  #:use-module (guix import node-lock)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-37)
  #:export (guix-import-node-lock))

(define (show-help)
  (display (G_ "Usage: guix import-node-lock [OPTION]... -f LOCKFILE GROUP
       guix import-node-lock [OPTION]... GROUP LOCKFILE
       guix import-node-lock -i CATALOG --delete-group GROUP
Import dependencies from an npm, pnpm, or Yarn Classic lockfile.

  -f, --lockfile=FILE    read FILE
  -i, --insert=CATALOG   update CATALOG instead of printing definitions
      --omit-dev         skip development dependencies (npm and pnpm)
      --only=URL         select an archive by URL (repeatable)
      --delete-group     remove GROUP from CATALOG
  -h, --help             display this help and exit
  -V, --version          display version information and exit\n")))

(define %options
  (cons* (option '(#\i "insert" "file-to-insert") #t #f
                 (lambda (_ name value opts) (acons 'file-to-insert value opts)))
         (option '("delete-group") #f #f
                 (lambda (_ name value opts) (acons 'delete-group? #t opts)))
         (option '(#\h "help") #f #f
                 (lambda _
                   (show-help)
                   (exit 0)))
         (option '(#\V "version") #f #f
                 (lambda _ (show-version-and-exit "guix import-node-lock")))
         (option '(#\f "lockfile") #t #f
                 (lambda (_ name value opts) (acons 'lockfile value opts)))
         (option '("omit-dev") #f #f
                 (lambda (_ name value opts) (acons 'omit-dev? #t opts)))
         (option '("only") #t #f
                 (lambda (_ name value opts) (acons 'only value opts)))
         '()))

(define (normalize-options args)
  ;; Guix expects long option arguments joined with "=". Also accept the
  ;; separate URL and lockfile operands used by earlier update commands.
  (match args
    (((and option (or "--insert" "--file-to-insert" "--only" "--lockfile")) value rest ...)
     (cons (string-append option "=" value) (normalize-options rest)))
    ((arg . rest) (cons arg (normalize-options rest)))
    (() '())))

(define-command (guix-import-node-lock . args)
  (category packaging)
  (synopsis "import dependencies from npm, pnpm, or Yarn Classic lockfiles")
  (let* ((opts (parse-command-line (normalize-options args) %options '(()) #:build-options? #f))
         (arguments (filter-map (match-lambda (('argument . value) value) (_ #f))
                                (reverse opts)))
         (lock (assoc-ref opts 'lockfile)))
    (define (import-lock group path)
      (let ((sources
             (node-lock->expressions
              path #:yq "yq" #:omit-dev? (assoc-ref opts 'omit-dev?)
              #:only (filter-map (match-lambda (('only . url) url) (_ #f)) opts))))
        (for-each (lambda (form)
                    (pretty-print-with-comments (current-output-port) form)
                    (newline))
                  (insert-node-inputs! (assoc-ref opts 'file-to-insert) group sources))))
    (when (assoc-ref opts 'delete-group?)
      (unless (and (assoc-ref opts 'file-to-insert) (not lock) (= (length arguments) 1))
        (leave (G_ "--delete-group requires -i and no lockfile~%"))))
    (match arguments
      ((group)
       (cond ((assoc-ref opts 'delete-group?)
              (insert-node-inputs! (assoc-ref opts 'file-to-insert) group #f))
             (lock (import-lock group lock))
             (else (leave (G_ "missing --lockfile~%")))))
      ((group path) (if lock (leave (G_ "duplicate lockfile~%")) (import-lock group path)))
      (_ (leave (G_ "expected a lockfile and group name~%"))))))
