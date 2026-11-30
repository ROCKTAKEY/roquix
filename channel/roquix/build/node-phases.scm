(define-module (roquix build node-phases)
  #:use-module (guix build utils)
  #:use-module (ice-9 match)
  #:export (install-node-inputs))

(define* (install-node-inputs #:key inputs #:allow-other-keys)
  "Install the declared workspace groups in order, with their own package managers."
  (unless (and (getenv "HOME") (access? (getenv "HOME") W_OK))
    (setenv "HOME" (mkdtemp (string-append (or (getenv "TMPDIR") "/tmp") "/node-home-XXXXXX"))))
  ;; Runtime phases also need the registry metadata written by the installer.
  (unless (getenv "npm_config_cache")
    (setenv "npm_config_cache"
            (mkdtemp (string-append (or (getenv "TMPDIR") "/tmp") "/npm-cache-XXXXXX"))))
  (setenv "npm_config_offline" "true")
  (unless (getenv "npm_config_script_shell")
    (setenv "npm_config_script_shell" (which "sh")))
  (for-each (match-lambda
              ((label . installer)
               (when (or (string=? label "node-install")
                         (string-prefix? "node-install-" label))
                 (invoke (string-append installer "/libexec/install")))))
            inputs))
