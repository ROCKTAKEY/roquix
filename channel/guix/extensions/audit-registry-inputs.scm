(define-module (guix extensions audit-registry-inputs)
  #:use-module (roquix registry-inputs)
  #:use-module (guix scripts)
  #:use-module (guix ui)
  #:use-module (ice-9 match)
  #:use-module (ice-9 regex)
  #:use-module (json)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-11)
  #:use-module ((rnrs base) #:select (vector-for-each))
  #:use-module (srfi srfi-37)
  #:use-module (web client)
  #:use-module (web response)
  #:use-module (rnrs bytevectors)
  #:export (guix-audit-registry-inputs audit-registry-inputs))

(define (catalog-file name)
  (or (search-path %load-path (string-append "roquix/packages/" name))
      (error "missing registry catalog file" name)))

(define (catalog-entries file constructor record!)
  (call-with-input-file (catalog-file file)
    (lambda (port)
      (let loop ((form (read port)) (entries '()))
        (match form
          (((or 'define 'define-public) binding
            ((? (lambda (x) (eq? x constructor)))
             (? string? name) (? string? version) _ ...))
           (record! binding name version)
           (loop (read port) (cons (cons name version) entries)))
          (((or 'define 'define-public) name (operator _ ...))
           (when (eq? operator constructor)
             (error "unrecognized registry entry" file name))
           (loop (read port) entries))
          ((? eof-object?)
           (when (null? entries) (error "empty registry catalog" file))
           entries)
          (_ (loop (read port) entries)))))))

(define (yarn-entries)
  (let ((lock (call-with-input-file (catalog-file "yarn/package-lock.json") json->scm)))
    (filter-map
     (match-lambda
       ((path . pkg)
        (and (string-prefix? "https://registry.npmjs.org/" (or (assoc-ref pkg "resolved") ""))
             (cons (or (assoc-ref pkg "name")
                       (regexp-substitute/global #f "^.*node_modules/" path 'post))
                   (assoc-ref pkg "version")))))
     (assoc-ref lock "packages"))))

(define* (queries ecosystem #:optional (record! (const #t)))
  (let ((entries
         (match ecosystem
           ("npm"
            (append (catalog-entries "npm-origins.scm" 'npm-archive record!)
                    (map (match-lambda
                           ((name . version)
                            (record! #f name version)
                            (cons name version)))
                         (yarn-entries))))
           ("crates.io"
            (catalog-entries "rust-crates.scm" 'crate-source record!)))))
    (map (match-lambda
           ((name . version)
            `((package . ((ecosystem . ,ecosystem) (name . ,name)))
              (version . ,version))))
         (delete-duplicates
          (sort entries (match-lambda*
                          (((a . x) (b . y))
                           (if (string=? a b) (string<? x y) (string<? a b)))))
          equal?))))

(define (audit-batch batch owners)
  (let-values (((response body)
                (http-post "https://api.osv.dev/v1/querybatch"
                           #:headers '((content-type . (application/json)))
                           #:body (scm->json-string `((queries . ,(list->vector batch)))))))
    (unless (= (response-code response) 200)
      (error "OSV request failed" (response-code response)))
    (let* ((data (json-string->scm (if (string? body) body (utf8->string body))))
           (results (vector->list (assoc-ref data "results")))
           (found? #f))
      (unless (= (length results) (length batch))
        (error "incomplete OSV response"))
      (for-each
       (lambda (query result)
         (when (assoc-ref result "next_page_token")
           (error "incomplete paginated OSV result"))
         (vector-for-each
          (lambda (advisory)
            (let* ((pkg (assoc-ref query 'package))
                   (eco (assoc-ref pkg 'ecosystem))
                   (name (assoc-ref pkg 'name))
                   (version (assoc-ref query 'version))
                   (users (hash-ref owners (list eco name version))))
              (format #t "~a ~a ~a ~a ~a~%" eco name version
                      (assoc-ref advisory "id")
                      (if (null? users) "unused" (string-join users ","))))
            (set! found? #t))
          (or (assoc-ref result "vulns") #())))
       batch results)
      found?)))

(define* (audit-registry-inputs #:key (ecosystems '("npm" "crates.io")) unused?)
  (let ((refs (registry-references (dirname (catalog-file "npm-origins.scm"))))
        (owners (make-hash-table))
        (unused '()))
    (define (collect ecosystem)
      (queries ecosystem
               (lambda (binding name version)
                 (let ((key (list ecosystem name version))
                       (users (if binding (hashq-ref refs binding '()) '("yarn"))))
                   ;; Yarn's independent lock may include an unused catalog pin.
                   (when (null? users) (set! unused (cons key unused)))
                   (hash-set! owners key
                              (lset-union equal? users (hash-ref owners key '())))))))
    (let ((all (append-map collect ecosystems)))
      (for-each (match-lambda
                  ((eco name version)
                   (format #t "unused ~a ~a ~a~%" eco name version)))
                (reverse unused))
      (if unused?
          (pair? unused)
          (let loop ((rest all) (found? (pair? unused)))
            (if (null? rest)
                (begin
                  (format (current-error-port) "Checked ~a registry inputs.~%" (length all))
                  found?)
                (let-values (((batch tail) (split-at rest (min 500 (length rest)))))
                  (loop tail (or (audit-batch batch owners) found?)))))))))

(define %options
  (list (option '("unused") #f #f
                (lambda (_ name arg opts) (acons 'unused #t opts)))
        (option '("inventory") #f #f
                (lambda (_ name arg opts) (acons 'inventory #t opts)))
        (option '("ecosystem") #t #f
                (lambda (_ name arg opts)
                  (unless (member arg '("npm" "crates.io"))
                    (error "unknown ecosystem" arg))
                  (acons 'ecosystem arg opts)))
        (option '(#\h "help") #f #f
                (lambda _
                  (display "Usage: guix audit-registry-inputs [--ecosystem npm|crates.io] [--inventory | --unused]\nCheck registry versions against OSV, print the offline inventory as JSON, or list unused pins offline.\n")
                  (exit 0)))
        (option '(#\V "version") #f #f
                (lambda _ (show-version-and-exit "guix audit-registry-inputs")))))

(define-command (guix-audit-registry-inputs . args)
  (category packaging)
  (synopsis "audit roquix registry inputs against OSV")
  (catch #t
    (lambda ()
      (let* ((opts (parse-command-line args %options '(()) #:build-options? #f))
             (eco (assoc-ref opts 'ecosystem)))
        (when (assoc-ref opts 'argument) (error "unexpected positional argument"))
        (let ((ecosystems (if eco (list eco) '("npm" "crates.io")))
              (unused? (assoc-ref opts 'unused)))
          (if (assoc-ref opts 'inventory)
              (begin
                (when unused? (error "--inventory and --unused are mutually exclusive"))
                (scm->json (list->vector (append-map queries ecosystems)))
                (newline))
              (exit (if (audit-registry-inputs #:ecosystems ecosystems #:unused? unused?)
                        1 0))))))
    (lambda (key . args)
      (when (eq? key 'quit) (apply throw key args))
      (print-exception (current-error-port) #f key args)
      (exit 2))))
