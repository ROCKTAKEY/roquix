;;; Trace shared registry bindings without evaluating package definitions.
(define-module (roquix registry-inputs)
  #:use-module (guix build utils)
  #:use-module (guix gexp)              ;read #~ and #$ in package files
  #:use-module (guix utils)
  #:use-module (ice-9 rdelim)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (registry-references prune-registry!))

(define (for-each-form file proc)
  (call-with-input-file file
    (lambda (port)
      (let loop ()
        (let ((form (read port)))
          (unless (eof-object? form)
            (proc form port)
            (loop)))))))

(define (for-each-symbol proc value)
  (cond ((symbol? value) (proc value))
        ((pair? value)
         (for-each-symbol proc (car value))
         (for-each-symbol proc (cdr value)))
        ((vector? value) (for-each-symbol proc (vector->list value)))))

(define (scheme-files directory)
  (find-files directory "\\.scm$" #:fail-on-error? #t))

(define (registry-references directory)
  "Index archive bindings by lockfile group, retaining direct Scheme users."
  (define bindings (make-hash-table))
  (define result (make-hash-table))
  (define (record! name label)
    (let ((labels (hashq-ref result name '())))
      (unless (member label labels)
        (hashq-set! result name (sort (cons label labels) string<?)))))
  (define (scan file)
    (let ((definitions (make-hash-table))
          (groups '())
          (direct (make-hash-table))
          (grouped (make-hash-table)))
      (define (note! symbol)
        (when (hashq-ref bindings symbol)
          (hashq-set! direct symbol #t)))
      (for-each-form file
        (lambda (form port)
          (match form
            (((or 'define 'define-public) (? symbol? name) body ...)
             (hashq-set! definitions name body)
             (for-each-symbol note! body))
            (((or 'define-node-inputs 'define-bun-lock-inputs 'define-cargo-inputs)
              lookup entries ...)
             (set! groups (append entries groups)))
            (_ (for-each-symbol note! form)))))
      (for-each
       (match-lambda
         ((key '=> inputs)
          (let ((seen (make-hash-table)))
            (define (visit symbol)
              (unless (hashq-ref seen symbol)
                (hashq-set! seen symbol #t)
                (when (hashq-ref bindings symbol)
                  (hashq-set! grouped symbol #t)
                  (record! symbol (symbol->string key)))
                (for-each-symbol visit (hashq-ref definitions symbol))))
            (for-each-symbol visit inputs))))
       groups)
      ;; Keep references outside lookup tables, including qualified (@ ...)
      ;; uses and snapshots with no stable alias.
      (hash-for-each
       (lambda (name _)
         (unless (hashq-ref grouped name)
           (record! name (substring file (1+ (string-length directory))))))
       direct)))
  (for-each
   (lambda (name)
     (let ((file (string-append directory "/" name)))
       (when (file-exists? file)
         (for-each-form file
           (lambda (form port)
             (match form
               (((or 'define 'define-public) name
                 ((or 'npm-archive 'crate-source) _ ...))
                (hashq-set! bindings name #t))
               (_ #f)))))))
   '("npm-origins.scm" "rust-crates.scm"))
  (for-each scan (scheme-files directory))
  result)

(define (prune-plan directory constructor index)
  "Return unused pins and a thunk to remove their definitions."
  (let* ((file (string-append directory "/"
                              (case constructor
                                ((npm-archive) "npm-origins.scm")
                                ((crate-source) "rust-crates.scm"))))
         (unused '())
         (ranges (make-hash-table))
         (cargo-table? #f)
         (kept '()))
    (for-each-form file
      (lambda (form port)
        (when (and (pair? form) (eq? (car form) 'define-cargo-inputs))
          (set! cargo-table? #t))
        (match form
          (((or 'define 'define-public) name (op package version _ ...))
           (if (and (eq? constructor op) (not (hashq-ref index name)))
               (begin
                 (set! unused (cons (list package version) unused))
                 (hash-set! ranges (source-property form 'line) (port-line port)))
               (set! kept (cons form kept))))
          (_ (set! kept (cons form kept))))))
    (when (and (eq? constructor 'crate-source) (not cargo-table?))
      (error "missing Cargo input table" file))
    (cons (reverse unused)
          (lambda ()
            (when (pair? unused)
              (rewrite-catalog file ranges kept))))))

(define (rewrite-catalog file ranges kept)
  (with-atomic-file-output file
    (lambda (output)
      (chmod output (stat:perms (stat file)))
      (call-with-input-file file
        (lambda (input)
          (let loop ((end -2))
            (let* ((line (port-line input))
                   (last (hash-ref ranges line end))
                   (text (read-line input 'concat)))
              (unless (eof-object? text)
                (unless (or (<= line last)
                            (and (= line (1+ last)) (string=? text "\n")))
                  (display text output))
                (loop last))))))
      ;; Refuse to drop neighbouring forms on non-standard line layouts.
      (force-output output)
      (let ((actual '()))
        (for-each-form (port-filename output)
          (lambda (form port) (set! actual (cons form actual))))
        (unless (equal? kept actual)
          (error "unexpected registry edits" file))))))

(define* (prune-registry! directory constructors #:key dry-run?)
  "Check all selected catalogs before writing. Return their unused pins."
  (let* ((index (registry-references directory))
         (plans (map (lambda (op) (prune-plan directory op index))
                     constructors)))
    (unless dry-run?
      (for-each (lambda (plan) ((cdr plan))) plans))
    (map car plans)))
