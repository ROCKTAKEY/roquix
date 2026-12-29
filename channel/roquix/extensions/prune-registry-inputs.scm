(define-module (roquix extensions prune-registry-inputs)
  #:use-module (guix scripts)
  #:use-module (guix ui)
  #:use-module (ice-9 match)
  #:use-module (roquix registry-inputs)
  #:use-module (srfi srfi-37)
  #:export (guix-prune-registry-inputs))

(define %options
  (list (option '("dry-run") #f #f
                (lambda (_ name arg opts) (acons 'dry-run #t opts)))
        (option '("ecosystem") #t #f
                (lambda (_ name arg opts)
                  (unless (member arg '("npm" "crates.io"))
                    (error "unknown ecosystem" arg))
                  (when (assoc-ref opts 'ecosystem)
                    (error "specify --ecosystem only once"))
                  (acons 'ecosystem arg opts)))
        (option '(#\h "help") #f #f
                (lambda _
                  (display "Usage: guix prune-registry-inputs [--dry-run] [--ecosystem npm|crates.io]
Remove unused registry definitions in the current roquix checkout.
  --dry-run       list unused definitions without writing files
  --ecosystem     restrict cleanup to npm or crates.io\n")
                  (exit 0)))
        (option '(#\V "version") #f #f
                (lambda _ (show-version-and-exit "guix prune-registry-inputs")))))

(define (prune ecosystems dry-run?)
  ;; Never use %load-path to select a checkout for editing.
  (let* ((dir "channel/roquix/packages")
         (lock (open dir O_RDONLY)))
    (dynamic-wind
      (lambda () (flock lock (if dry-run? LOCK_SH LOCK_EX)))
      (lambda ()
        (when (member "npm" ecosystems)
          (for-each
           (lambda (file)
             (unless (file-exists? (string-append dir "/" file))
               (error "missing registry consumer" file)))
           '("node-packages.scm" "bun-bootstrap/lock-inputs.scm")))
        (let ((constructors (map (match-lambda
                                   ("npm" 'npm-archive)
                                   ("crates.io" 'crate-source))
                                 ecosystems)))
          (for-each
           (lambda (ecosystem pins)
             (for-each
              (match-lambda
                ((name version)
                 (format #t "~a ~a ~a ~a~%" (if dry-run? "unused" "removed")
                         ecosystem name version)))
              pins))
           ecosystems
           (prune-registry! dir constructors #:dry-run? dry-run?))))
      (lambda () (close-port lock)))))

;; Guix expects long option operands joined with "=".
(define (normalize-options args)
  (match args
    (("--ecosystem" value rest ...)
     (cons (string-append "--ecosystem=" value) (normalize-options rest)))
    ((head . rest) (cons head (normalize-options rest)))
    (() '())))

(define-command (guix-prune-registry-inputs . args)
  (category packaging)
  (synopsis "remove unused registry inputs in a roquix checkout")
  (catch #t
    (lambda ()
      (let* ((opts (parse-command-line (normalize-options args) %options '(()) #:build-options? #f))
             (eco (assoc-ref opts 'ecosystem)))
        (when (assoc-ref opts 'argument) (error "unexpected positional argument"))
        (prune (if eco (list eco) '("npm" "crates.io")) (assoc-ref opts 'dry-run))))
    (lambda (key . args)
      (when (eq? key 'quit) (apply throw key args))
      (print-exception (current-error-port) #f key args)
      (exit 2))))
