(define-module (roquix home services xremap)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu services)
  #:use-module (gnu services configuration)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (roquix home services niri)
  #:use-module (rosenthal home services desktop)
  #:export (home-xremap-configuration
            home-xremap-configuration?
            home-xremap-configuration-xremap
            home-xremap-configuration-config-file
            home-xremap-configuration-session
            home-xremap-shepherd-service
            home-xremap-service-type))

(define (xremap-config-file? value)
  (or (file-like? value) (string? value)))

(define (graphical-session? value)
  (memq value '(wayland x11)))

(define-configuration/no-serialization home-xremap-configuration
  (xremap
   package
   "The xremap package built for your compositor.")
  (session
   graphical-session
   "The graphical session to wait for, either @code{wayland} or @code{x11}.")
  (config-file
   xremap-config-file
   "File name or file-like object containing the xremap configuration.
Relative file names are resolved against @env{HOME} at service startup."))

(define (needs-niri-session? config)
  (string=? (package-name (home-xremap-configuration-xremap config))
            "xremap-niri"))

(define (home-xremap-shepherd-service config)
  (let ((package (home-xremap-configuration-xremap config))
        (file (home-xremap-configuration-config-file config)))
    (list
     (shepherd-service
      (provision '(xremap))
      (requirement (if (needs-niri-session? config)
                       '(niri-session)
                       '(graphical-session)))
      (documentation "Remap input events with xremap.")
      (modules '((shepherd support)))
      (start
       #~(lambda ()
           (let* ((path #$file)
                  (file (if (absolute-file-name? path)
                            path
                            (in-vicinity (getenv "HOME") path))))
             (unless (access? file R_OK)
               (error "xremap: cannot read configuration" file))
             (unless (access? "/dev/uinput" W_OK)
               (error "xremap: cannot write to /dev/uinput; check udev rules and input group membership"))
             ;; Rosenthal sets the display in Shepherd when the session starts.
             ((make-forkexec-constructor
               (list #$(file-append package "/bin/xremap") "--watch=device" file)
               #:environment-variables (environ)
               #:log-file (in-vicinity %user-log-dir "xremap.log"))))))
      (stop #~(make-kill-destructor))))))

(define home-xremap-service-type
  (service-type
   (name 'home-xremap)
   (extensions
    (list (service-extension home-shepherd-service-type
                             home-xremap-shepherd-service)
          (service-extension home-niri-session-service-type
                             needs-niri-session?)
          (service-extension home-graphical-session-service-type
                             home-xremap-configuration-session)))
   (description
    "Run xremap after the graphical session starts.  The user needs access
to the input devices and write access to @file{/dev/uinput}.")))
