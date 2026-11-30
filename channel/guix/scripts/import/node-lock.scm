(define-module (guix scripts import node-lock)
  #:use-module (guix ui)
  #:use-module (guix scripts)
  #:use-module (guix scripts import)
  #:use-module (guix import node-lock)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-37)
  #:export (guix-import-node-lock))

(define %options
  (cons* (option '("file-to-insert") #f #t
                 (lambda (_ name value opts) (acons 'file-to-insert value opts)))
         (option '("delete-group") #f #f
                 (lambda (_ name value opts) (acons 'delete-group? #t opts)))
         (option '(#\h "help") #f #f
                 (lambda _
                   (display "Usage: guix import [-i CATALOG] node-lock -f LOCKFILE GROUP [--omit-dev] [--only URL]...\n")
                   (display "       guix import -i CATALOG node-lock --delete-group GROUP\n")
                   (exit 0)))
         (option '(#\V "version") #f #f
                 (lambda _ (show-version-and-exit "guix import node-lock")))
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
    (((and option (or "--only" "--lockfile")) value rest ...)
     (cons (string-append option "=" value) (normalize-options rest)))
    ((arg . rest) (cons arg (normalize-options rest)))
    (() '())))

(define (guix-import-node-lock . args)
  (let* ((opts (parse-command-line (normalize-options args) %options '(()) #:build-options? #f))
         (arguments (filter-map (match-lambda (('argument . value) value) (_ #f))
                                (reverse opts)))
         (lock (assoc-ref opts 'lockfile)))
    (define (import-lock group path)
      (insert-node-inputs! (assoc-ref opts 'file-to-insert) group
        (node-lock->expressions path #:omit-dev? (assoc-ref opts 'omit-dev?)
                                #:only (filter-map (match-lambda (('only . url) url) (_ #f)) opts))))
    (match arguments
      ((group)
       (cond ((assoc-ref opts 'delete-group?)
              (unless (and (assoc-ref opts 'file-to-insert) (not lock))
                (leave (G_ "--delete-group requires -i and no lockfile~%")))
              (insert-node-inputs! (assoc-ref opts 'file-to-insert) group #f))
             (lock (import-lock group lock))
             (else (leave (G_ "missing --lockfile~%")))))
      ((group path) (if lock (leave (G_ "duplicate lockfile~%")) (import-lock group path)))
      (_ (leave (G_ "expected a lockfile and group name~%"))))))
