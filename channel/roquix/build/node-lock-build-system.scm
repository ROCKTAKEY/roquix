(define-module (roquix build node-lock-build-system)
  #:use-module ((guix build node-build-system) #:prefix node:)
  #:use-module (guix build utils)
  #:use-module (roquix build node-phases)
  #:use-module ((guix build gnu-build-system) #:prefix gnu:)
  #:export (%standard-phases node-build))

(define node-build node:node-build)

(define %standard-phases
  (modify-phases node:%standard-phases
    ;; The workspace installer sets HOME and lets npm link workspace executables.
    (delete 'set-home)
    (delete 'patch-dependencies)
    (delete 'delete-lockfiles)
    (delete 'configure)
    (add-before 'patch-generated-file-shebangs 'install-node-inputs install-node-inputs)
    (delete 'repack)
    (delete 'build-addon)
    (delete 'link-bins)
    (replace 'install (assoc-ref gnu:%standard-phases 'install))))
