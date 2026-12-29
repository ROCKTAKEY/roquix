(define-module (roquix packages guix-extra-profile)
  #:use-module (gnu packages package-management)
  #:use-module (guix build-system guile)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module ((guix search-paths) #:select ($GUIX_EXTENSIONS_PATH))
  #:use-module (roquix guix-extension))

(define-public guix-extra-profile
  (package
    (name "guix-extra-profile")
    (version "0.1.0")
    (source (extension-source "extra-profile"))
    (build-system guile-build-system)
    (arguments
     (extension-arguments "extra-profile"
                          #:modules default-scheme-file-regexp))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Manage named Guix profiles")
    (description "This Guix extension manages named profiles and composes
them into shell environments.")
    (license license:gpl3+)))
