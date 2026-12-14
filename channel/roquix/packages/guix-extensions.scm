(define-module (roquix packages guix-extensions)
  #:use-module (gnu packages package-management)
  #:use-module (gnu packages textutils)
  #:use-module (guix gexp)
  #:use-module (guix build-system guile)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module ((guix search-paths) #:select ($GUIX_EXTENSIONS_PATH))
  #:use-module (roquix guix-extension))

(define-public guix-import-node-lock
  (package
    (name "guix-import-node-lock")
    (version "0.1.0")
    (source (extension-source "import-node-lock"))
    (build-system guile-build-system)
    (arguments
     (extension-arguments
      "import-node-lock"
      #:substitutions
      (list #~(("\"yq\"") (object->string #$(file-append yq "/bin/yq"))))))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Import npm, pnpm and Yarn Classic lockfiles")
    (description "This Guix extension generates dependency definitions from Node lockfiles
and updates groups in a shared roquix catalog.")
    (license license:gpl3+)))

(define-public guix-import-pub
  (package
    (name "guix-import-pub")
    (version "0.1.0")
    (source (extension-source "import-pub"))
    (build-system guile-build-system)
    (arguments
     (extension-arguments
      "import-pub"
      #:substitutions
      (list #~(("\"yq\"") (object->string #$(file-append yq "/bin/yq"))))))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Import Dart Pub lockfiles")
    (description "This Guix extension generates dependency definitions from pubspec.lock
and updates groups in a shared roquix catalog.")
    (license license:gpl3+)))

(define-public guix-import-bun
  (package
    (name "guix-import-bun")
    (version "0.1.0")
    (source (extension-source "import-bun"))
    (build-system guile-build-system)
    (arguments (extension-arguments "import-bun"))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Import Bun lockfiles")
    (description "This Guix extension generates authenticated dependency definitions from
Bun lockfiles and updates roquix input groups.")
    (license license:gpl3+)))

(define-public guix-import-maven
  (package
    (name "guix-import-maven")
    (version "0.1.0")
    (source (extension-source "import-maven"))
    (build-system guile-build-system)
    (arguments (extension-arguments "import-maven"))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Import Java libraries from Maven Central")
    (description "This Guix extension generates Guix package definitions from Maven
Central POMs and source archives.")
    (license license:gpl3+)))

(define-public guix-audit-channel
  (package
    (name "guix-audit-channel")
    (version "0.1.0")
    (source (extension-source "audit-channel"))
    (build-system guile-build-system)
    (arguments (extension-arguments "audit-channel"))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Audit roquix packages and registry inputs")
    (description "This Guix extension checks roquix packages against Guix CVE data and
registry dependencies against OSV.")
    (license license:gpl3+)))

(define-public guix-audit-registry-inputs
  (package
    (name "guix-audit-registry-inputs")
    (version "0.1.0")
    (source (extension-source "audit-registry-inputs"))
    (build-system guile-build-system)
    (arguments (extension-arguments "audit-registry-inputs"))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Audit roquix registry inputs")
    (description "This Guix extension lists registry inputs and checks npm and crates.io
dependencies against OSV.")
    (license license:gpl3+)))

(define-public guix-prune-registry-inputs
  (package
    (name "guix-prune-registry-inputs")
    (version "0.1.0")
    (source (extension-source "prune-registry-inputs"))
    (build-system guile-build-system)
    (arguments (extension-arguments "prune-registry-inputs"))
    (native-inputs (list guix))
    (inputs (list (lookup-package-input guix "guile")))
    (native-search-paths (list $GUIX_EXTENSIONS_PATH))
    (home-page "https://github.com/ROCKTAKEY/roquix")
    (synopsis "Prune unused roquix registry inputs")
    (description "This Guix extension finds and removes unused registry definitions in a
roquix checkout.")
    (license license:gpl3+)))
