(define-module (guix import pub)
  #:use-module (guix base32)
  #:use-module (guix git)
  #:use-module (guix hash)
  #:use-module (guix read-print)
  #:use-module (guix utils)
  #:use-module (ice-9 match)
  #:use-module (ice-9 popen)
  #:use-module (ice-9 regex)
  #:use-module (ice-9 textual-ports)
  #:use-module (json)
  #:use-module (srfi srfi-1)
  #:export (pub-lock->definitions import-pub-inputs))

(define %header
  '(define-module (roquix packages dart-packages)
     #:use-module (roquix build-system dart)
     #:export (lookup-pub-inputs)))

(define (read-lock file yq)
  (let* ((pipe (open-pipe* OPEN_READ yq "-p=yaml" "-o=json" "."
                           (canonicalize-path file)))
         (data (get-string-all pipe)))
    (unless (zero? (close-pipe pipe))
      (error "cannot parse pubspec.lock" file))
    (or (assoc-ref (json-string->scm data) "packages")
        (error "missing packages in pubspec.lock" file))))

(define* (pub-lock->definitions file #:key (yq "yq"))
  "Return source definitions for locked pub.dev archives and Git checkouts in FILE."
  (filter-map
   (match-lambda
     ((name . entry)
      (match (assoc-ref entry "source")
        ("hosted"
         (let* ((description (assoc-ref entry "description"))
                (version (assoc-ref entry "version"))
                (hash (assoc-ref description "sha256")))
           (unless (and (equal? name (assoc-ref description "name"))
                        (equal? "https://pub.dev" (assoc-ref description "url"))
                        (string-match "^[a-zA-Z_][a-zA-Z_0-9]*$" name)
                        (string? version)
                        (string-match "^[0-9][a-zA-Z0-9.+-]*$" version)
                        (string? hash)
                        (string-match "^[0-9a-f]{64}$" hash))
             (error "expected a pub.dev package with a locked SHA256" name))
           (let ((id (string->symbol (string-append "pub-" name "-" version))))
             `(define ,id (pub-source ,name ,version ,hash)))))
        ((or "sdk" "path") #f)
        ("git"
         (let* ((description (assoc-ref entry "description"))
                (url (assoc-ref description "url"))
                (commit (assoc-ref description "resolved-ref"))
                (path (or (assoc-ref description "path") ".")))
           (unless (and (string-match "^[a-zA-Z_][a-zA-Z_0-9]*$" name)
                        (string? url) (string-prefix? "https://" url)
                        (string? commit) (string-match "^[0-9a-f]{40}$" commit)
                        (string? path) (string-match "^[a-zA-Z0-9_.+-][a-zA-Z0-9_./+-]*$" path)
                        (not (member ".." (string-split path #\/))))
             (error "expected a pinned HTTPS Git dependency" name))
           (let* ((checkout (update-cached-checkout url #:ref (cons 'commit commit)))
                  (hash (bytevector->nix-base32-string (file-hash* checkout)))
                  (id (string->symbol (string-append "pub-" name "-git-" commit))))
             `(define ,id (pub-git-source ,name ,url ,commit ,path ,hash)))))
        (source (error "unknown Pub source" name source)))))
   (read-lock file yq)))

(define (catalog-forms file)
  ;; Read data only.  Refuse to overwrite a hand-written module.
  (if (and (file-exists? file) (positive? (stat:size (stat file))))
      (call-with-input-file file
        (lambda (port)
          (unless (equal? (read port) %header)
            (error "not a Dart package catalog" file))
          (let loop ((definitions '()))
            (match (read port)
              ((and form ('define id (or ('pub-source _ _ _)
                                    ('pub-git-source _ _ _ _ _))))
               (loop (acons id form definitions)))
              (('define-pub-inputs 'lookup-pub-inputs groups ...)
               (unless (eof-object? (read port))
                 (error "unexpected trailing forms" file))
               (values definitions groups))
              (_ (error "invalid Dart package catalog" file))))))
      (values '() '())))

(define (symbol<? a b)
  (string<? (symbol->string a) (symbol->string b)))

(define* (import-pub-inputs lock group file #:key (yq "yq"))
  "Replace GROUP in FILE, preserving archives used by other groups.
Without FILE, return the source definitions for printing."
  (unless (string-match "^[a-z][a-z0-9-]*$" group)
    (error "invalid Pub group" group))
  (let ((sources (pub-lock->definitions lock #:yq yq))
        (key (string->symbol group)))
    (if (not file)
        sources
        (call-with-values (lambda () (catalog-forms file))
          (lambda (definitions groups)
            (define updated
              (sort (acons key `(=> (list ,@(sort (map cadr sources) symbol<?)))
                           (alist-delete key groups))
                    (lambda (a b) (symbol<? (car a) (car b)))))
            (define live
              (delete-duplicates
               (append-map (match-lambda ((_ '=> ('list ids ...)) ids))
                           updated)))
            (for-each
             (lambda (form)
               (let* ((id (cadr form)) (old (assq-ref definitions id)))
                 (when (and old (not (equal? old form)))
                   (error "conflicting Pub archive" id))
                 (set! definitions (acons id form definitions))))
             sources)
            (with-atomic-file-output file
              (lambda (port)
                (chmod port #o644)
                (display ";;; Generated by guix import-pub.\n\n" port)
                (for-each
                 (lambda (form)
                   (pretty-print-with-comments port form)
                   (newline port) (newline port))
                 (cons %header
                       (map (lambda (id)
                              (or (assq-ref definitions id)
                                  (error "undefined Pub archive" id)))
                            (sort live symbol<?))))
                (pretty-print-with-comments
                 port `(define-pub-inputs lookup-pub-inputs ,@updated))
                (newline port)))
            '())))))
