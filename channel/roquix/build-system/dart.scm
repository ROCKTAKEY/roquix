(define-module (roquix build-system dart)
  #:use-module (gcrypt base16)
  #:use-module (guix download)
  #:use-module (ice-9 match)
  #:use-module (guix store)
  #:use-module (guix utils)
  #:use-module (guix gexp)
  #:use-module (guix monads)
  #:use-module (guix search-paths)
  #:use-module (guix build-system)
  #:use-module (guix build-system gnu)
  #:use-module (guix packages)
  #:use-module (gnu packages base)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages python)
  #:use-module (gnu packages version-control)
  #:use-module (gnu packages commencement)
  #:export (%dart-build-system-modules
            lower
            dart-build
            dart-build-system
            pub-inputs))

(define (pub-inputs packages)
  "Return inputs for pub.dev PACKAGES, each a name, version and hexadecimal
SHA256 from pubspec.lock."
  (map (match-lambda
         ((name version hash)
          (let ((id (string-append name "-" version)))
            (list (string-append "pub:" id ":" hash)
                  (origin
                    (method url-fetch)
                    (uri (string-append "https://pub.dev/api/archives/"
                                        id ".tar.gz"))
                    (sha256 (base16-string->bytevector hash)))))))
       packages))

(define %dart-build-system-modules
  `((roquix build dart-build-system)
    (guix build copy-build-system)
    ,@%default-gnu-imported-modules))

(define (default-flutter)
  "Return the default Flutter package, resolved lazily."
  (let ((module (resolve-interface '(roquix packages flutter))))
    (module-ref module 'flutter)))

(define* (lower name
                #:key source inputs native-inputs outputs system target
                (flutter (default-flutter))
                #:allow-other-keys
                #:rest arguments)
  "Return a bag for NAME from the given arguments."
  (define private-keywords
    '(#:target #:inputs #:native-inputs #:flutter))
  (bag
    (name name)
    (system system)
    (host-inputs `(,@(if source
                         `(("source" ,source))
                         '())
                   ,@inputs
                   ,@(standard-packages)))
    (build-inputs `(("flutter" ,flutter)
                    ("gcc-toolchain" ,gcc-toolchain)
                    ("binutils" ,binutils)
                    ("git-minimal" ,git-minimal)
                    ("which" ,which)
                    ("util-linux" ,util-linux)
                    ("python-minimal" ,python-minimal)
                    ("tar" ,tar)
                    ,@native-inputs))
    (outputs outputs)
    (build dart-build)
    (arguments
     (strip-keyword-arguments private-keywords arguments))))

(define* (dart-build name inputs
                     #:key
                     guile source
                     (outputs '("out"))
                     (install-plan '(("." "./")))
                     (build-command '("flutter" "build" "linux"
                                       "--release" "--no-pub"))
                     (build-directory ".")
                     (pub-get? #t)
                     (search-paths '())
                     (phases '(@ (roquix build dart-build-system)
                                 %standard-phases))
                     (system (%current-system))
                     (target #f)
                     (substitutable? #t)
                     (imported-modules %dart-build-system-modules)
                     (modules '((roquix build dart-build-system)
                                (guix build utils))))
  "Build SOURCE using INSTALL-PLAN, and with INPUTS."
  (define builder
    (with-imported-modules imported-modules
      #~(begin
          (use-modules #$@modules)

          #$(with-build-variables inputs outputs
              #~(dart-build #:source #+source
                            #:system #$system
                            #:outputs %outputs
                            #:inputs %build-inputs
                            #:install-plan
                            '#$(if (pair? install-plan)
                                  (sexp->gexp install-plan)
                                  install-plan)
                            #:build-command
                            '#$(sexp->gexp build-command)
                            #:build-directory #$build-directory
                            #:pub-get? #$pub-get?
                            #:search-paths
                            '#$(map search-path-specification->sexp
                                    search-paths)
                            #:phases #$(if (pair? phases)
                                           (sexp->gexp phases)
                                           phases))))))

  (mlet %store-monad ((guile (package->derivation (or guile (default-guile))
                                                  system #:graft? #f)))
    (gexp->derivation name builder
                      #:system system
                      #:target target
                      #:substitutable? substitutable?
                      #:graft? #f
                      #:guile-for-build guile)))

(define dart-build-system
  (build-system
    (name 'dart)
    (description "Build system for Dart and Flutter packages")
    (lower lower)))
