(use-modules (gnu home)
             (gnu home services desktop)
             (gnu services)
             (roquix home services dex))

;; Use this variant only when Guix Home provides the session bus.
(home-environment
 (services
  (list (service home-dbus-service-type)
        (service home-dex-service-type
                 (home-dex-configuration
                  (home-dbus? #t)
                  (environment "sway"))))))
