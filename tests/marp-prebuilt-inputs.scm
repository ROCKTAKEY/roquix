(use-modules (guix build utils)
             (roquix build marp)
             (rnrs bytevectors)
             (rnrs io ports)
             (srfi srfi-64))

(test-begin "marp-prebuilt-inputs")
(let ((directory (mkdtemp "/tmp/marp-prebuilt-inputs.XXXXXX")))
  (dynamic-wind
    (const #t)
    (lambda ()
      (for-each
       (lambda (entry)
         (let ((file (string-append directory "/" (car entry))))
           (call-with-output-file file
             (lambda (port)
               (put-bytevector port (u8-list->bytevector (cdr entry)))))
           (test-error (car entry) #t (check-marp-build-inputs directory))
           (test-assert "input survives the check" (file-exists? file))
           (test-assert "verified build is accepted"
             (begin (check-marp-build-inputs directory (lambda (path) (string=? path file))) #t))
           (delete-file file)))
       '(("elf" 127 69 76 70) ("pe" 77 90 144 0)
         ("macho" 207 250 237 254) ("fat-macho" 202 254 186 190)
         ("module.wasm" 0 97 115 109) ("archive.a" 33 60 97 114 99 104 62 10)
         ("thin.a" 33 60 116 104 105 110 62 10) ("llvm.bc" 66 67 192 222)))
      (let ((script (string-append directory "/script.js")))
        (call-with-output-file script (lambda (port) (display "// source" port)))
        (test-assert "plain JavaScript passes" (begin (check-marp-build-inputs directory) #t))
        (call-with-output-file script
          (lambda (port) (display "const wasm = 'AGFzbQEAAAA=';" port)))
        (test-error "embedded WebAssembly requires a recipe" #t
                    (check-marp-build-inputs directory))))
    (lambda () (delete-file-recursively directory))))
(let ((runner (test-runner-current)))
  (test-end "marp-prebuilt-inputs")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
