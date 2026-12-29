(define-module (roquix packages guix-extra-profile)
  #:use-module (roquix guix-extension))

(define-public guix-extra-profile
  (guix-extension "extra-profile" "Manage named Guix profiles"
                  "This Guix extension manages named profiles and composes
them into shell environments."
                  #:directories '("roquix/extra-profiles")))
