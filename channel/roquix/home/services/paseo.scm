(define-module (roquix home services paseo)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu services)
  #:use-module (guix gexp)
  #:use-module (roquix packages paseo)
  #:export (home-paseo-service-type))

(define (home-paseo-shepherd-service package)
  (list
   (shepherd-service
    (provision '(paseo))
    (documentation "Run the Paseo coding agent daemon.")
    (start #~(make-forkexec-constructor
              (list #$(file-append package "/bin/paseo") "daemon" "run")
              #:directory (getenv "HOME")))
    (stop #~(make-kill-destructor #:grace-period 30)))))

(define home-paseo-service-type
  (service-type
   (name 'home-paseo)
   (extensions
    (list (service-extension home-shepherd-service-type
                             home-paseo-shepherd-service)
          (service-extension home-profile-service-type list)))
   (default-value paseo)
   (description
    "Run the Paseo daemon as the current user and install its client in the
Home profile.  The service value is the Paseo package to use.")))
