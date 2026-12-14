(use-modules (guix packages)
             (roquix packages discord)
             (srfi srfi-64))

(test-begin "discord-container")

(let ((args (package-arguments discord)))
  (test-equal "persistent home belongs to the Discord sandbox"
    "discord" (cadr (memq #:desktop-application args)))
  (test-equal "files are selected through the file chooser portal"
    '(FileChooser) (cadr (memq #:desktop-portals args)))
  (test-assert "calls enable both playback and microphone forwarding"
    (and (cadr (memq #:desktop-audio? args))
         (cadr (memq #:desktop-microphone? args))))
  (test-assert "outbound connections use the private network"
    (and (cadr (memq #:desktop-network? args)) (not (memq #:network? args))))
  (test-assert "host files and session sockets have no extra mappings"
    (not (or (memq #:share args) (memq #:expose args)
             (memq #:preserve-environment args)))))

(let ((runner (test-runner-current)))
  (test-end "discord-container")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
