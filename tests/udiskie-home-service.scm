(use-modules (gnu home services)
             (gnu home services shepherd)
             (gnu packages freedesktop)
             (gnu services)
             (gnu services shepherd)
             (guix gexp)
             (guix monads)
             (guix packages)
             (guix store)
             (roquix home services udiskie)
             (rosenthal home services desktop)
             (srfi srfi-1)
             (srfi srfi-64))

(define (extension-value instance target)
  (let ((extension
         (find (lambda (ext) (eq? target (service-extension-target ext)))
               (service-type-extensions (service-kind instance)))))
    ((service-extension-compute extension) (service-value instance))))

(define %user-log-dir "/test/log")
(define* (make-forkexec-constructor command #:key log-file environment-variables)
  (lambda () (cons command environment-variables)))

(define (start-procedure spec)
  (with-store store
    (eval (lowered-gexp-sexp
           (run-with-store store
             (lower-gexp (shepherd-service-start spec) #:graft? #f)))
          (current-module))))

(test-begin "udiskie-home-service")
(define default (service home-udiskie-service-type))
(define spec (car (extension-value default home-shepherd-service-type)))
(test-equal "default to Wayland" 'wayland
  (extension-value default home-graphical-session-service-type))
(test-error "reject unknown sessions" #t
  (home-udiskie-configuration (session 'unknown)))
(test-equal "install udiskie" (list udiskie)
  (extension-value default home-profile-service-type))
(test-equal "wait for the session bus and display" '(dbus graphical-session)
  (shepherd-service-requirement spec))
(test-assert "restart on failure" (shepherd-service-respawn? spec))
(define start (start-procedure spec))
(setenv "WAYLAND_DISPLAY" "wayland-7")
(setenv "DBUS_SESSION_BUS_ADDRESS" "unix:path=/test/bus")
(let ((launch (start)))
  (test-equal "automount with notifications and no tray"
    '("--automount" "--notify" "--no-tray") (cdar launch))
  (test-assert "inherit session variables at launch"
    (and (member "WAYLAND_DISPLAY=wayland-7" (cdr launch))
         (member "DBUS_SESSION_BUS_ADDRESS=unix:path=/test/bus" (cdr launch)))))

(define alternate (package (inherit udiskie) (name "custom-udiskie")))
(define custom
  (service home-udiskie-service-type
           (home-udiskie-configuration
            (udiskie alternate)
            (session 'x11)
            (automount? #f)
            (notify? #f)
            (tray? #t))))
(test-equal "request X11 display detection" 'x11
  (extension-value custom home-graphical-session-service-type))
(test-equal "install the selected package" (list alternate)
  (extension-value custom home-profile-service-type))
(let* ((spec (car (extension-value custom home-shepherd-service-type)))
       (start (start-procedure spec)))
  (setenv "DISPLAY" ":7")
  (let* ((launch (start))
         (command (car launch)))
    (test-assert "inherit the X11 display at launch"
      (member "DISPLAY=:7" (cdr launch)))
    (test-assert "run the selected package"
      (string-suffix? (string-append "-" (package-full-name alternate "-")
                                    "/bin/udiskie")
                      (car command)))
    (test-equal "tray only" '("--no-automount" "--no-notify" "--tray")
      (cdr command))))

(let ((runner (test-runner-current)))
  (test-end "udiskie-home-service")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
