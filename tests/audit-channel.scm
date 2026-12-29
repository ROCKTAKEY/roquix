;; Exercise the audit with a stub OSV query against a catalog with a pin also used by Yarn.
(use-modules (guix build utils) (roquix extensions audit-registry-inputs)
             (guix utils) (srfi srfi-64))

(test-begin "audit-channel")
(define runner (test-runner-current))
(call-with-temporary-directory
 (lambda (root)
   (define dir (string-append root "/roquix/packages/"))
   (define (put name text)
     (call-with-output-file (string-append dir name)
       (lambda (port) (display text port))))
   (define (check status expected)
     (let ((out (open-output-string)) (queries #f) (users #f))
       (test-equal "unused findings" status
         (with-output-to-port out
           (lambda ()
             (audit-registry-inputs
              #:check-batch (lambda (batch owners)
                              (set! queries batch)
                              (set! users (hash-ref owners '("npm" "x" "1")))
                              #f)))))
       (test-equal "both versions queried once" 2 (length queries))
       (test-assert "Yarn remains a user" (member "yarn" users))
       (test-equal "offline report" expected (get-output-string out))))
   (mkdir-p (string-append dir "yarn"))
   (put "yarn/package-lock.json"
        "{\"packages\":{\"node_modules/x\":{\"version\":\"1\",\"resolved\":\"https://registry.npmjs.org/x/-/x-1.tgz\"}}}")
   (put "npm-origins.scm" "(define-public npm-x@1 (npm-archive \"x\" \"1\" \"hash\"))")
   (put "rust-crates.scm" "(define rust-y (crate-source \"y\" \"2\" \"hash\"))")
   (let ((old %load-path))
     (dynamic-wind
       (lambda () (set! %load-path (cons root old)))
       (lambda ()
         (check #t "unused npm x 1\nunused crates.io y 2\n")
         (put "consumer.scm" "(define inputs (list rust-y npm-x@1))")
         (check #f ""))
       (lambda () (set! %load-path old))))))
(test-end "audit-channel")
(exit (zero? (test-runner-fail-count runner)))
