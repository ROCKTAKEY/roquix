(define-module (roquix home services swayidle)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu packages window-management)
  #:use-module (gnu services)
  #:use-module (gnu services configuration)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (rosenthal home services desktop)
  #:use-module (srfi srfi-1)
  #:export (home-swayidle-configuration
            swayidle-timeout
            home-swayidle-service-type))

(define (swayidle-command? value)
  (or (string? value) (file-like? value) (gexp? value)))

(define-maybe/no-serialization swayidle-command)

(define (idle-seconds? value)
  (and (exact-integer? value) (>= value 0)))

(define-configuration/no-serialization swayidle-timeout
  (seconds
   idle-seconds
   "Number of idle seconds before running the command.")
  (command
   swayidle-command
   "Shell command to run when the timeout expires.")
  (resume
   maybe-swayidle-command
   "Optional command to run when activity resumes after this timeout."))

(define (swayidle-timeouts? value)
  (and (list? value) (every swayidle-timeout? value)))

(define (swayidle-config-file? value)
  (or (string? value) (file-like? value)))

(define-maybe/no-serialization string)
(define-maybe/no-serialization swayidle-config-file)
(define-maybe/no-serialization idle-seconds)

(define-configuration/no-serialization home-swayidle-configuration
  (swayidle
   (package swayidle)
   "The swayidle package to run.")
  (config-file
   maybe-swayidle-config-file
   "Path or file-like object to read in addition to the events below.
When omitted, swayidle searches its usual configuration paths.")
  (debug?
   (boolean #f)
   "Enable debug logging.")
  (wait?
   (boolean #f)
   "Wait for each command to finish before processing further events.")
  (seat
   maybe-string
   "Wayland seat name.  When omitted, swayidle chooses a seat.")
  (timeouts
   (swayidle-timeouts '())
   "List of @code{swayidle-timeout} records.  Commands may be shell
strings, file-like objects or G-expressions evaluating to strings.")
  (before-sleep
   maybe-swayidle-command
   "Command to run before the system sleeps.")
  (after-resume
   maybe-swayidle-command
   "Command to run when the system wakes from sleep.")
  (lock
   maybe-swayidle-command
   "Command to run when the session receives a lock request.")
  (unlock
   maybe-swayidle-command
   "Command to run when the session receives an unlock request.")
  (idlehint
   maybe-idle-seconds
   "Idle seconds before reporting the session as idle to elogind."))

(define (swayidle-arguments config)
  (define* (option name value #:optional (convert identity))
    (if (maybe-value-set? value)
        (list name (convert value))
        '()))

  (define (timeout-arguments timeout)
    (append (list "timeout"
                  (number->string (swayidle-timeout-seconds timeout))
                  (swayidle-timeout-command timeout))
            (option "resume" (swayidle-timeout-resume timeout))))

  (append
   (option "-C" (home-swayidle-configuration-config-file config))
   (if (home-swayidle-configuration-debug? config) '("-d") '())
   (if (home-swayidle-configuration-wait? config) '("-w") '())
   (option "-S" (home-swayidle-configuration-seat config))
   (append-map timeout-arguments (home-swayidle-configuration-timeouts config))
   (option "before-sleep" (home-swayidle-configuration-before-sleep config))
   (option "after-resume" (home-swayidle-configuration-after-resume config))
   (option "lock" (home-swayidle-configuration-lock config))
   (option "unlock" (home-swayidle-configuration-unlock config))
   (option "idlehint" (home-swayidle-configuration-idlehint config)
           number->string)))

(define (home-swayidle-shepherd-service config)
  (let ((package (home-swayidle-configuration-swayidle config))
        (arguments (swayidle-arguments config)))
    (list
     (shepherd-service
      (provision '(swayidle))
      (requirement '(graphical-session))
      (documentation "Run commands on Wayland idle events.")
      (modules '((shepherd support)))
      (start
       #~(lambda ()
           ;; The graphical session sets WAYLAND_DISPLAY at start time.
           ((make-forkexec-constructor
             (list #$(file-append package "/bin/swayidle") #$@arguments)
             #:environment-variables (environ)
             #:log-file (in-vicinity %user-log-dir "swayidle.log")))))
      (stop #~(make-kill-destructor))))))

(define home-swayidle-service-type
  (service-type
   (name 'home-swayidle)
   (extensions
    (list (service-extension home-shepherd-service-type
                             home-swayidle-shepherd-service)
          (service-extension home-graphical-session-service-type
                             (const 'wayland))))
   (default-value (home-swayidle-configuration))
   (description
    "Run swayidle after the Wayland session starts.  By default swayidle
reads events from @file{$XDG_CONFIG_HOME/swayidle/config} or
@file{$HOME/.swayidle/config}.")))
