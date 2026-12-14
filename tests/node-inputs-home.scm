;; Run with guix home build -L channel -d tests/node-inputs-home.scm.
;; Force both packages through Home lowering without preloading the catalog.
(use-modules (gnu home) (gnu services)
             (roquix home services procshelf)
             (roquix home services t3code))
(home-environment
 (services (list (service home-procshelf-service-type)
                 (service home-t3code-service-type))))
