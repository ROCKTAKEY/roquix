(use-modules (gnu home)
             (gnu services)
             (roquix home services dex))

(home-environment
 (services (list (service home-dex-service-type))))
