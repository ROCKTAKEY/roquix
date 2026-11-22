(use-modules (guix packages)
             (roquix packages discord)
             (srfi srfi-64))

(test-begin "discord-container")

(let ((args (package-arguments discord-container)))
  (test-equal "persistent home belongs to the Discord sandbox"
    "discord" (cadr (memq #:desktop-application args)))
  (test-assert "outbound connections use the private network"
    (and (cadr (memq #:desktop-network? args)) (not (memq #:network? args))))
  (test-assert "host files and session sockets have no extra mappings"
    (not (or (memq #:share args) (memq #:expose args)
             (memq #:preserve-environment args)))))

(let ((runner (test-runner-current)))
  (test-end "discord-container")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
