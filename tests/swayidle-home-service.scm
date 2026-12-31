(use-modules (gnu home services shepherd)
             (gnu services)
             (gnu services configuration)
             (gnu services shepherd)
             (guix gexp)
             (guix monads)
             (guix store)
             (roquix home services swayidle)
             (srfi srfi-1)
             (srfi srfi-64))

(define %user-log-dir "/test/log")
(define* (make-forkexec-constructor command #:key log-file environment-variables)
  (lambda () (list command log-file environment-variables)))

(define (start-procedure service)
  (with-store store
    (eval (lowered-gexp-sexp
           (run-with-store store
             (lower-gexp (shepherd-service-start service) #:graft? #f)))
          (current-module))))

(define (shepherd-spec instance)
  (let ((extension
         (find (lambda (extension)
                 (eq? (service-extension-target extension)
                      home-shepherd-service-type))
               (service-type-extensions (service-kind instance)))))
    (car ((service-extension-compute extension) (service-value instance)))))

(test-begin "swayidle-home-service")
(define default-service
  (shepherd-spec (service home-swayidle-service-type)))
(test-equal "wait for Wayland" '(graphical-session)
  (shepherd-service-requirement default-service))
(test-equal "leave configuration discovery to swayidle" '()
  (cdar ((start-procedure default-service))))
(test-error "reject negative timeout" #t
  (swayidle-timeout (seconds -1) (command "lock")))
(test-error "require a timeout command" #t
  (swayidle-timeout (seconds 60)))
(test-error "reject unstructured timeouts" #t
  (home-swayidle-configuration (timeouts '("timeout" "300" "lock"))))
(test-error "reject fractional idlehint" #t
  (home-swayidle-configuration (idlehint 1/2)))
(test-error "reject invalid command" #t
  (home-swayidle-configuration (before-sleep #t)))

(test-equal "unset inherited options and keep zero idlehint"
  '("idlehint" "0")
  (let* ((base (home-swayidle-configuration
                (seat "seat0")
                (before-sleep "lock")))
         (config (home-swayidle-configuration
                  (inherit base)
                  (seat %unset-value)
                  (before-sleep %unset-value)
                  (idlehint 0)))
         (spec (shepherd-spec (service home-swayidle-service-type config))))
    (cdar ((start-procedure spec)))))

(define config
  (home-swayidle-configuration
   (config-file (plain-file "idle.conf" "# Additional events\n"))
   (debug? #t)
   (wait? #t)
   (seat "seat0")
   (timeouts
    (list (swayidle-timeout
           (seconds 300)
           (command #~(string-append "lock" " -f")))
          (swayidle-timeout
           (seconds 600)
           (command "power off")
           (resume "power on"))))
   (before-sleep "lock -f")
   (after-resume "wake")
   (lock "lock")
   (unlock "unlock")
   (idlehint 60)))

(define start
  (start-procedure (shepherd-spec (service home-swayidle-service-type config))))
(setenv "WAYLAND_DISPLAY" "wayland-7")
(let ((spec (start)))
  (test-assert "run the packaged binary"
    (string-suffix? "/bin/swayidle" (caar spec)))
  (test-equal "configuration option" "-C" (cadar spec))
  (test-assert "lower the configuration file"
    (string-suffix? "-idle.conf" (caddar spec)))
  (test-equal "keep resume paired with its timeout and preserve commands"
    '("-d" "-w" "-S" "seat0"
      "timeout" "300" "lock -f"
      "timeout" "600" "power off" "resume" "power on"
      "before-sleep" "lock -f" "after-resume" "wake"
      "lock" "lock" "unlock" "unlock" "idlehint" "60")
    (cdddar spec))
  (test-equal "log file" "/test/log/swayidle.log" (cadr spec))
  (test-assert "inherit the display at start time"
    (member "WAYLAND_DISPLAY=wayland-7" (caddr spec))))

(let ((runner (test-runner-current)))
  (test-end "swayidle-home-service")
  (exit (if (zero? (test-runner-fail-count runner)) 0 1)))
