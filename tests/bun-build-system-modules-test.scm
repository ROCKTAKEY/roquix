(use-modules (roquix build-system bun)
             ((roquix build-system node) #:select (node-inputs))
             (srfi srfi-64))

(define workspace-module
  '(roquix build bun-build-system workspaces))

(define jsonc-module
  '(roquix build bun-build-system jsonc))

(test-begin "bun-build-system-modules")

(test-assert "application builds import workspace support"
  (member workspace-module %bun-build-system-modules))

(test-assert "application builds import Bun lock parsing support"
  (member jsonc-module %bun-build-system-modules))

(test-assert "node_modules materialization excludes application support"
  (and (not (member workspace-module
                    %bun-node-modules-build-system-modules))
       (not (member jsonc-module
                    %bun-node-modules-build-system-modules))))

(test-equal "Bun application selected by package name" '("node-install")
  (map car (node-inputs 'opencode)))

(for-each
 (lambda (lock)
   (test-equal (string-append "application dependency input for " lock)
     '("node-install")
     (map car (node-inputs '%opencode-2.3.2-npm-inputs #:lockfile lock))))
 '("bun.lock" "bun.lockb"))

(test-equal "Bun 1.3 default cache uses the Wyhash11 of the prerelease"
  "@scope/tool@1.0.0-50d49428a66e9f35@@@1"
  ((@@ (roquix build-system bun) registry-cache-name)
   "https://registry.npmjs.org/@scope/tool/-/tool-1.0.0-beta.tgz"))

(test-error "a missing Bun group fails at package evaluation"
  #t (node-inputs 'unknown #:lockfile "bun.lock"))

(let ((runner (test-runner-current)))
  (test-end "bun-build-system-modules")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
