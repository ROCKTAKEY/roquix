(define-module (roquix packages playwright)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:use-module (roquix build-system node)
  #:use-module (roquix packages node-wasm))

(define-public playwright-core-dist
  (package
    (inherit playwright-webp-wasm)
    (name "playwright-core-dist")
    (build-system node-lock-build-system)
    (native-inputs (node-inputs 'playwright-build))
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'bootstrap)
          (replace 'build
            (lambda _
              (copy-recursively #$playwright-webp-wasm "packages/utils/webp")
              ;; The stable test-runner workspace only serves Playwright's own tests.
              (substitute* "utils/build/build.js"
                (("steps.push\\(new GroupStep\\(updateSteps\\)\\);") ""))
              (invoke "node" "utils/build/build.js" "--disable-install")))
          (replace 'check
            (lambda _
              (invoke "node" "packages/playwright-core/cli.js" "--version")))
          (replace 'install
            (lambda _
              (for-each (lambda (file) (install-file file "packages/playwright-core"))
                        '("LICENSE" "NOTICE"))
              (invoke "node" "utils/pack_package.js" "playwright-core" "playwright-core-1.64.1.tgz")
              (install-file "playwright-core-1.64.1.tgz" #$output))))))))
