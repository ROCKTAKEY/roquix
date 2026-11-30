(use-modules (guix packages)
             (roquix packages node-packages)
             (srfi srfi-1)
             (srfi srfi-64))

(define marp
  (false-if-exception
   (module-ref (resolve-interface '(roquix packages marp)) 'marp-cli)))

(test-begin "marp-package")
(test-assert "Marp CLI is available from the channel" (package? marp))
(when (package? marp)
  (test-assert "Rollup's native parser is a source-built input"
    (any (lambda (entry)
           (and (string-suffix? "/rollup-4.63.1.tgz" (car entry))
                (= 4 (length entry))
                (pair? (force (list-ref entry 3)))))
         (lookup-node-inputs 'marp)))
  (test-assert "slide export includes a browser"
    (assoc-ref (package-inputs marp) "ungoogled-chromium")))
(let ((runner (test-runner-current)))
  (test-end "marp-package")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
