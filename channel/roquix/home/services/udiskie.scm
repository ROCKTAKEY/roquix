(define-module (roquix home services udiskie)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu services)
  #:use-module (gnu services configuration)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix records)
  #:use-module (rosenthal home services desktop)
  #:export (home-udiskie-configuration
            home-udiskie-service-type))

(define (graphical-session? value)
  (memq value '(wayland x11)))

(define-configuration/no-serialization home-udiskie-configuration
  (udiskie
   (package udiskie)
   "The udiskie package to install and run.")
  (session
   (graphical-session 'wayland)
   "The graphical session to wait for, either @code{wayland} or @code{x11}.")
  (automount?
   (boolean #t)
   "Automatically mount new devices.")
  (notify?
   (boolean #t)
   "Show desktop notifications.")
  (tray?
   (boolean #f)
   "Show a system tray icon."))

(define (home-udiskie-shepherd-service config)
  (match-record config <home-udiskie-configuration>
      (udiskie automount? notify? tray?)
    (list
     (shepherd-service
      (provision '(udiskie))
      (requirement '(dbus graphical-session))
      (documentation "Manage removable media with udiskie.")
      (respawn? #t)
      (modules '((shepherd support)))
      (start
       #~(lambda ()
           ;; Rosenthal sets the display when the graphical session starts.
           ((make-forkexec-constructor
             (list #$(file-append udiskie "/bin/udiskie")
                   #$(if automount? "--automount" "--no-automount")
                   #$(if notify? "--notify" "--no-notify")
                   #$(if tray? "--tray" "--no-tray"))
             #:environment-variables (environ)
             #:log-file (in-vicinity %user-log-dir "udiskie.log")))))
      (stop #~(make-kill-destructor))))))

(define home-udiskie-service-type
  (service-type
   (name 'home-udiskie)
   (extensions
    (list (service-extension home-profile-service-type
                             (compose list home-udiskie-configuration-udiskie))
          (service-extension home-shepherd-service-type
                             home-udiskie-shepherd-service)
          (service-extension home-graphical-session-service-type
                             home-udiskie-configuration-session)))
   (default-value (home-udiskie-configuration))
   (description
    "Run udiskie when the Home D-Bus and graphical session are ready.")))
