(use-modules (gnu home)
             (gnu packages rust-apps)
             (gnu services)
             (guix gexp)
             (roquix home services xremap))

;; Relative paths to Stow-managed files are resolved against $HOME.
;; To import a file next to this example into the store, use
;; (config-file (local-file "config.yml")) instead.
(home-environment
 (services
  (list (service home-xremap-service-type
                 (home-xremap-configuration
                  (xremap xremap-niri)
                  (session 'wayland)
                  (config-file ".config/xremap/config.yml"))))))
