(define-module (roquix home services niri)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu services)
  #:use-module (guix gexp)
  #:use-module (rosenthal home services desktop)
  #:export (home-niri-session-service-type
            home-niri-session-shepherd-service))

(define (home-niri-session-shepherd-service enabled?)
  (if enabled?
      (list
       (shepherd-service
        (provision '(niri-session))
        (requirement '(graphical-session))
        (documentation "Publish the current Niri IPC socket in Shepherd.")
        (modules '((shepherd support) (ice-9 ftw) (ice-9 regex)))
        (respawn? #f)
        (start
         #~(lambda ()
             (let* ((display (or (getenv "WAYLAND_DISPLAY")
                                 (error "Niri requires WAYLAND_DISPLAY")))
                    (pattern (string-append "^niri[.]"
                                            (regexp-quote (basename display))
                                            "[.][0-9]+[.]sock$")))
               (define (niri-socket? name)
                 (and (string-match pattern name)
                      (let ((st (false-if-exception
                                 (lstat (in-vicinity %user-runtime-dir name)))))
                        (and st (eq? 'socket (stat:type st))))))
               ;; Niri can create its IPC socket after the Wayland display.
               (let loop ((retries 5))
                 (let ((sockets (or (scandir %user-runtime-dir niri-socket?) '())))
                   (cond
                    ((and (null? sockets) (positive? retries))
                     (sleep 1)
                     (loop (- retries 1)))
                    ((= 1 (length sockets))
                     (let ((path (in-vicinity %user-runtime-dir (car sockets))))
                       (perform-service-action (lookup-service 'graphical-session)
                                               'set-environment
                                               (string-append "NIRI_SOCKET=" path))
                       path))
                    (else
                     (error "Expected one Niri IPC socket" display sockets))))))))
        (stop #~(lambda (path)
                  (when (equal? path (getenv "NIRI_SOCKET"))
                    (unsetenv "NIRI_SOCKET"))
                  #f))))
      '()))

(define home-niri-session-service-type
  (service-type
   (name 'home-niri-session)
   (extensions
    (list (service-extension home-shepherd-service-type
                             home-niri-session-shepherd-service)
          (service-extension home-graphical-session-service-type
                             (lambda (enabled?) (and enabled? 'wayland)))))
   (compose identity)
   (extend (lambda (enabled? requests)
             (or enabled? (and (memq #t requests) #t))))
   (default-value #f)
   (description
    "Set @env{NIRI_SOCKET} in Shepherd for services requiring
@code{niri-session}.  Enable with @code{#t} or extend with @code{#t}
from a service that needs Niri.")))
