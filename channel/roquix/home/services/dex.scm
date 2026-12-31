(define-module (roquix home services dex)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages xdisorg)
  #:use-module (gnu services)
  #:use-module (gnu services configuration)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (rosenthal home services desktop)
  #:export (home-dex-configuration
            home-dex-configuration?
            home-dex-configuration-dex
            home-dex-configuration-session
            home-dex-configuration-environment
            home-dex-configuration-home-dbus?
            home-dex-service-type))

(define (graphical-session? value)
  (memq value '(wayland x11)))

(define (desktop-name? value)
  (or (not value) (and (string? value) (not (string-null? value)))))

(define-configuration/no-serialization home-dex-configuration
  (dex (package dex) "The dex package.")
  (session (graphical-session 'wayland) "Wait for Wayland or X11.")
  (environment (desktop-name #f)
               "Desktop name for dex, defaulting to the first XDG desktop.")
  (home-dbus? (boolean #f)
              "Wait for the D-Bus daemon provided by home-dbus-service-type."))

(define (dex-shepherd-services config)
  (let ((package (home-dex-configuration-dex config))
        (environment (home-dex-configuration-environment config)))
    (list
     (shepherd-service
      (provision '(dex))
      (requirement (if (home-dex-configuration-home-dbus? config)
                       '(graphical-session dbus)
                       '(graphical-session)))
      (documentation "Run XDG autostart entries after the display is ready.")
      ;; Keep the service started after dex exits.  A one-shot service would
      ;; run again when Guix Home reloads the Shepherd configuration.
      (modules '((srfi srfi-1)))
      (respawn? #f)
      (start
       #~(lambda ()
           (let* ((current (getenv "XDG_CURRENT_DESKTOP"))
                  ;; GDM can export several names.  dex matches one literally.
                  (desktop (or #$environment
                               (and current (car (string-split current #\:))))))
             (unless (and desktop (not (string-null? desktop)))
               (error "dex: set environment or supply XDG_CURRENT_DESKTOP"))
             (unless (getenv "DBUS_SESSION_BUS_ADDRESS")
               (error "dex: missing DBUS_SESSION_BUS_ADDRESS"))
             ;; Shepherd's default environment predates display discovery.
             (let ((variables
                    (cons (string-append "XDG_CURRENT_DESKTOP="
                                         (or #$environment current))
                          (remove (lambda (entry)
                                    (string-prefix? "XDG_CURRENT_DESKTOP=" entry))
                                  (environ)))))
               (define (run . command)
                 (status:exit-val
                  (spawn-command command #:environment-variables variables)))
               (and (eqv? 0 (run #$(file-append dbus "/bin/dbus-update-activation-environment")
                                 "WAYLAND_DISPLAY" "DISPLAY" "XDG_CURRENT_DESKTOP"))
                    ;; dex reports individual Exec failures on stderr and
                    ;; exits 1 after processing the remaining entries.
                    ;; Retrying the whole pass would launch them twice.
                    (case (run #$(file-append package "/bin/dex")
                               "--autostart" "--environment" desktop)
                      ((0 1) #t)
                      (else #f)))))))
      (stop #~(const #f))))))

(define home-dex-service-type
  (service-type
   (name 'home-dex)
   (extensions
    (list (service-extension home-shepherd-service-type dex-shepherd-services)
          (service-extension home-graphical-session-service-type
                             home-dex-configuration-session)))
   (default-value (home-dex-configuration))
   (description
    "Update the D-Bus activation environment and run XDG autostart entries
when the graphical session becomes available to the user Shepherd.")))
