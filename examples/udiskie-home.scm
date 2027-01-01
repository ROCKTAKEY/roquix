(use-modules (gnu home)
             (gnu home services desktop)
             (gnu services)
             (roquix home services udiskie))

(home-environment
 (services
  (list (service home-dbus-service-type)
        (service home-udiskie-service-type))))
