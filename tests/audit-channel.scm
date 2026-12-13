;; Exercise the offline CLI against a catalog with a pin also used by Yarn.
(use-modules (guix build utils) (guix extensions audit-channel)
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
     (let ((out (open-output-string)))
       (test-equal "offline exit status" status
         (catch 'quit
           (lambda ()
             (with-output-to-port out (lambda () (guix-audit-channel "--unused"))))
           (lambda (key code) code)))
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
         (check 1 "unused npm x 1\nunused crates.io y 2\n")
         (put "consumer.scm" "(define inputs (list rust-y npm-x@1))")
         (check 0 ""))
       (lambda () (set! %load-path old))))))
(test-end "audit-channel")
(exit (zero? (test-runner-fail-count runner)))
