(define-module (roquix import npm-archive)
  #:use-module (guix base64)
  #:use-module (guix build utils)
  #:use-module (guix utils)
  #:use-module (gcrypt hash)
  #:use-module (ice-9 match)
  #:use-module (ice-9 rdelim)
  #:export (with-catalog-output verified-archive-sha256 npm-origin-name with-npm-origins))

(define (verified-archive-sha256 fetch url integrity)
  "Return the SHA-256 of the downloaded bytes after checking lock INTEGRITY.
A pinned Git archive can lack an integrity field."
  (let ((port (fetch url)))
    (dynamic-wind
      (const #t)
      (lambda ()
        (if integrity
            (match (string-split integrity #\-)
              ((algorithm expected)
               (let ((algorithm (match algorithm
                                  ("sha1" (hash-algorithm sha1))
                                  ("sha256" (hash-algorithm sha256))
                                  ("sha384" (hash-algorithm sha384))
                                  ("sha512" (hash-algorithm sha512))
                                  (_ (error "unsupported lockfile integrity" url integrity)))))
                 (call-with-values (lambda () (open-hash-input-port algorithm port))
                   (lambda (input lock-digest)
                     (let ((digest (port-sha256 input)))
                       (unless (equal? (lock-digest) (base64-decode expected))
                         (error "archive integrity mismatch" url))
                       digest)))))
              (_ (error "invalid lockfile integrity" url)))
            (port-sha256 port)))
      (lambda () (close-port port)))))

(define (npm-origin-name name version)
  (string->symbol (string-append "npm-" name "@" version)))

(define (with-catalog-output file write-catalog)
  "Keep single-line WARNING comments attached to the following definition
or dependency line when regenerating FILE.  Drop warnings for removed lines."
  (define warnings (make-hash-table))
  (define (for-each-line port proc)
    (let loop ()
      (let ((line (read-line port 'concat)))
        (unless (eof-object? line)
          (proc line (string-trim-both line))
          (loop)))))
  (when (file-exists? file)
    (call-with-input-file file
      (lambda (port)
        (let ((warning #f))
          (for-each-line port
            (lambda (_ text)
              (when (and warning (not (string-null? text)))
                (hash-set! warnings text warning))
              (set! warning (and (string-prefix? ";; WARNING: " text) text))))))))
  (with-atomic-file-output file
    (lambda (port)
      (chmod port #o644)
      (if (zero? (hash-count (const #t) warnings))
          (write-catalog port)
          (call-with-input-string (call-with-output-string write-catalog)
            (lambda (input)
              (for-each-line input
                (lambda (line text)
                  (let ((warning (hash-ref warnings text)))
                    (when warning
                      (display (substring line 0 (string-skip line char-set:whitespace)) port)
                      (display warning port)
                      (newline port)))
                  (display line port)))))))))

(define (with-npm-origins file proc)
  (let* ((parent (dirname file))
         (dir (if (and (string=? (basename parent) "bun-bootstrap")
                       (string=? (basename file) "lock-inputs.scm"))
                  (dirname parent) parent))
         (catalog (string-append dir "/npm-origins.scm"))
         (lock (open dir O_RDONLY)))
    (dynamic-wind
      (lambda () (flock lock LOCK_EX))
      (lambda ()
        (if (file-exists? catalog)
            (let ((hashes (make-hash-table)) (changed? #f))
              (define (register name version incoming)
                (let* ((key (list name version)) (old (hash-ref hashes key)))
                  (cond ((and old incoming (not (equal? old incoming)))
                         (error "conflicting npm archive hashes" name version))
                        (old #t)
                        (incoming (hash-set! hashes key incoming) (set! changed? #t))
                        (else (error "missing npm archive" key)))
                  (or old incoming)))
              (define header
                (call-with-input-file catalog
                  (lambda (port)
                    (let ((header (read port)))
                      (let loop ()
                        (match (read port)
                          ((? eof-object?) #t)
                          (('define-public binding ('npm-archive name version hash))
                           (unless (eq? binding (npm-origin-name name version))
                             (error "unexpected npm origin name" binding))
                           (hash-set! hashes (list name version)
                                      (match hash
                                        ((? string? digest) digest)
                                        (('content-hash digest 'sha256)
                                         (set! changed? #t)
                                         digest)))
                           (loop))))
                      header))))
              (define (save)
                (when changed?
                  (with-catalog-output catalog
                    (lambda (port)
                      (display ";;; Registry tarballs shared by the Node and Bun lockfile importers.\n" port)
                      (format port "(define-module ~s\n  #:use-module (roquix packages npm-registry))\n" (cadr header))
                      (for-each
                       (match-lambda
                         ((name version)
                          (format port "\n(define-public ~s\n  (npm-archive ~s ~s\n               ~s))\n"
                                  (npm-origin-name name version) name version
                                  (hash-ref hashes (list name version)))))
                       (sort (hash-map->list (lambda (key value) key) hashes)
                             (lambda (a b)
                               (if (string=? (car a) (car b))
                                   (string<? (cadr a) (cadr b))
                                   (string<? (car a) (car b))))))))))
              (proc register save))
            (proc #f (lambda () #t))))
      (lambda () (close-port lock)))))
