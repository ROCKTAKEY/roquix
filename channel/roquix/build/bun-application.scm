(define-module (roquix build bun-application)
  #:use-module ((roquix build bun-build-system) #:prefix bun:)
  #:use-module (roquix build bun-build-system workspaces)
  #:use-module (roquix build node-phases)
  #:use-module (guix build utils)
  #:use-module (srfi srfi-1)
  #:export (%standard-phases)
  #:re-export ((bun:bun-build . bun-build)))

(define %standard-phases
  (modify-phases bun:%standard-phases
    (replace 'link-bun-workspaces
      (lambda* (#:key inputs #:allow-other-keys #:rest arguments)
        (if (any (lambda (input)
                   (let ((label (car input)))
                     (or (string=? label "node-install")
                         (string-prefix? "node-install-" label)))) inputs)
            (apply install-node-inputs arguments)
            (apply link-bun-workspaces arguments))))))
