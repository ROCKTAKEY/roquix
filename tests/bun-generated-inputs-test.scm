(use-modules (guix import bun)
             (ice-9 textual-ports)
             (srfi srfi-1)
             (srfi srfi-13)
             (srfi srfi-64))

(define repository-root
  (dirname (dirname (current-filename))))

(define generated-file
  (string-append repository-root
                 "/channel/roquix/packages/node-packages.scm"))

(define bootstrap-file
  (string-append repository-root "/channel/roquix/packages/bun-bootstrap/lock-inputs.scm"))

(test-begin "bun-generated-inputs")

(let ((entries (extract-bun-lock-inputs generated-file))
      (bootstrap (extract-bun-lock-inputs bootstrap-file)))
  (test-equal "OpenCode has one stable key" '(opencode) (map car entries))
  (test-assert "bootstrap versions coexist"
    (every (lambda (key) (assq key bootstrap))
           '(%bun-1.0.7-npm-inputs %bun-1.3.14-npm-inputs
             %bun-1.4.4-npm-inputs %bun-1.4.4-bun-error-npm-inputs
             %bun-1.4.4-node-fallbacks-npm-inputs)))
  (test-assert "every group contains its package list"
    (every (lambda (entry)
             (and (pair? (caddr entry)) (eq? 'list (car (caddr entry)))))
           (append entries bootstrap))))

(let ((source (call-with-input-file bootstrap-file get-string-all)))
  (test-assert "registry archives use the shared catalog"
               (string-contains source "(source npm-"))
  (test-assert "lockfile integrity hashes are not retained"
               (not (string-contains source "(content-hash")))
  (test-assert "all importer hash requests are resolved"
               (not (string-contains source "(bun-import-"))))

(for-each
 (lambda (relative)
   (let ((source
          (call-with-input-file (string-append repository-root "/" relative)
            get-string-all)))
     (test-assert (string-append relative
                                 " derives no hash from lock integrity")
                  (not (string-contains source "(content-hash")))))
 '("tests/bun-offline-node-modules-package.scm"
   "tests/bun-node-modules-layout-package.scm"))

(for-each
 (lambda (relative)
   (let ((source
          (call-with-input-file (string-append repository-root "/" relative)
            get-string-all)))
     (test-assert (string-append relative " does not include fragments")
                  (not (string-contains source "include-from-path")))))
 '("channel/roquix/packages/bun-bootstrap/npm-inputs.scm"
   "channel/roquix/packages/node-packages.scm"))

(let ((runner (test-runner-current)))
  (test-end "bun-generated-inputs")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
